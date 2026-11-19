/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../network/xunlei_api.dart';
import 'account_repository.dart';

/// 迅雷 access_token 自动续期。
///
/// 对齐原版 `XunleiResolveRepository.ensureFreshToken` +
/// `XunleiAccountRepository.updateTokens`：
/// - 用 JWT 的 `exp` 判断，剩余不超过 [refreshSkewSeconds] 秒（含已过期）就续期；
/// - 用 `refresh_token` 换新 token 后**只更新 accessToken / refreshToken**，
///   昵称、备注、登录时间、主账号标记都保持不变；
/// - 续期失败抛 [XunleiException]（「迅雷登录已过期，请重新登录」），引导重新登录。
///
/// 原版是在每次取链 / 401 时才惰性刷新；Flutter 侧目前在启动、回到前台时
/// 调用 [refreshExpiring] 做一次同样的临期检查，后续迅雷云盘请求可直接用
/// [ensureFresh] 取到有效 token。
class XunleiTokenService {
  XunleiTokenService(this._repository, {XunleiApi? api})
    : _api = api ?? XunleiApi();

  final AccountRepository _repository;
  final XunleiApi _api;

  static const String platformId = 'xunlei';
  static const String loginExpiredMessage = '迅雷登录已过期，请重新登录';

  /// 与原版 `ensureFreshToken` 一致：剩余 ≤ 60s 就续期，避免请求踩在过期边界上。
  static const int refreshSkewSeconds = 60;

  /// 同一账号的并发续期合并成一次：refresh_token 可能轮换，两个请求同时刷新
  /// 会有一个拿到已失效的旧 refresh_token。
  final Map<String, Future<Account>> _inflight = {};

  /// 是否需要在本次使用前续期。
  ///
  /// 取不到 `exp`（非 JWT / 格式损坏）时与原版一样按「需要续期」处理。
  bool needsRefresh(Account account, {DateTime? now}) {
    final accessToken = account.credential['accessToken'] ?? '';
    final exp = XunleiApi.jwtExp(accessToken);
    if (exp <= 0) return true;
    final nowSeconds = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    return exp - nowSeconds <= refreshSkewSeconds;
  }

  /// 取该账号的有效登录态：未临期直接返回最新一行，临期则续期并落库。
  ///
  /// 账号已被删除 / refresh_token 为空 / 服务端拒绝统一抛
  /// [XunleiException]（[loginExpiredMessage]）。
  Future<Account> ensureFresh(Account account) async {
    final latest = await _repository.byId(account.id);
    if (latest == null) throw const XunleiException(loginExpiredMessage);
    if (!needsRefresh(latest)) return latest;
    return _refreshSingleFlight(latest);
  }

  /// 检查并续期所有迅雷临期账号；单个账号失败不影响其他账号。
  ///
  /// 非迅雷平台不会被读取或写回。
  Future<void> refreshExpiring() async {
    final accounts = await _repository.byPlatform(platformId);
    for (final account in accounts) {
      try {
        await ensureFresh(account);
      } catch (_) {
        // 续期失败不能在启动/回前台时打扰用户；真正用到 token 时
        // [ensureFresh] 会再抛明确的「请重新登录」。
      }
    }
  }

  /// 服务端明确返回 401 时强制续期一次（不走临期判断）。
  Future<Account> forceRefresh(Account account) async {
    final latest = await _repository.byId(account.id);
    if (latest == null) throw const XunleiException(loginExpiredMessage);
    return _refreshSingleFlight(latest);
  }

  Future<Account> _refreshSingleFlight(Account account) {
    final running = _inflight[account.id];
    if (running != null) return running;

    late final Future<Account> future;
    future = _refresh(account).whenComplete(() {
      if (identical(_inflight[account.id], future)) {
        _inflight.remove(account.id);
      }
    });
    _inflight[account.id] = future;
    return future;
  }

  Future<Account> _refresh(Account account) async {
    // 并发期间账号可能被退出 / 换号：重新读一次，失败就按登录过期处理
    final latest = await _repository.byId(account.id);
    if (latest == null) throw const XunleiException(loginExpiredMessage);

    final refreshToken = latest.credential['refreshToken'] ?? '';
    if (refreshToken.isEmpty) {
      throw const XunleiException(loginExpiredMessage);
    }

    // 旧版本 Flutter 网页登录可能没把兜底 device_id 写回凭据：原版会生成一个
    // 并落库，这里补上，避免续期请求带空的 X-Device-Id。
    var deviceId = latest.credential['deviceId'] ?? '';
    final generatedDeviceId = deviceId.isEmpty;
    if (generatedDeviceId) {
      deviceId = XunleiApi.newDeviceId();
    }

    final tokens = await _api.refreshToken(
      refreshToken: refreshToken,
      deviceId: deviceId,
      authType: latest.credential['authType'] ?? '',
    );
    if (tokens == null) {
      throw const XunleiException(loginExpiredMessage);
    }

    // 对齐原版 `updateTokens(at, nrt)`：直接覆盖成服务端返回值（包括空的
    // refresh_token），不做「为空就保留旧值」的猜测。
    final updated = await _repository.updateCredential(
      latest.id,
      (credential) => {
        ...credential,
        if (generatedDeviceId) 'deviceId': deviceId,
        'accessToken': tokens.$1,
        'refreshToken': tokens.$2,
      },
    );
    if (updated == null) throw const XunleiException(loginExpiredMessage);
    return updated;
  }
}
