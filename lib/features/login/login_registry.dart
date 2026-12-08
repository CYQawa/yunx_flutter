/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:dio/dio.dart';

import '../../data/network/http_client.dart';
import '../../data/network/quark_constants.dart';
import '../../data/network/video/video_parsers.dart';
import '../../data/network/video/video_platform.dart';
import '../../data/network/xunlei_api.dart';
import '../../data/network/xunlei_web_credential.dart';
import 'login_copy.dart';
import 'login_spec.dart';

/// 各平台登录配置表。
///
/// 顺序与 Android 版网盘页一致：夸克 → UC → 迅雷 → 百度 → 139 → 123 → 115 → 光鸭
/// → 蓝奏云优享版 → 蓝奏云。凭证判定条件来自各平台 Constants 的 `isValidCookie`。
final List<LoginSpec> loginSpecs = [
  LoginSpec(
    platformId: 'quark',
    copy: quarkLoginCopy,
    displayName: '夸克网盘',
    loginUrl: 'https://pan.quark.cn/?fr=pc&platform=pc',
    source: CredentialSource.cookie,
    requiredCookies: const ['__pus', '__puus'],
    userAgent: QuarkConstants.userAgent,
    validate: (credential) => _accountInfoNickname(
      'https://pan.quark.cn/account/info',
      credential['cookie'] ?? '',
      QuarkConstants.apiUserAgent,
    ),
  ),
  LoginSpec(
    platformId: 'uc',
    copy: ucLoginCopy,
    displayName: 'UC 网盘',
    loginUrl: 'https://drive.uc.cn/',
    source: CredentialSource.cookie,
    requiredCookies: const ['__pus', '__puus'],
    validate: (credential) => _accountInfoNickname(
      'https://drive.uc.cn/account/info',
      credential['cookie'] ?? '',
      LoginSpec.defaultUserAgent,
    ),
  ),
  LoginSpec(
    platformId: 'xunlei',
    displayName: '迅雷网盘',
    kind: LoginKind.xunlei,
    loginUrl: XunleiWebCredential.loginUrl,
    source: CredentialSource.localStorage,
    copy: xunleiWebLoginCopy,
  ),
  LoginSpec(
    platformId: 'baidu',
    copy: baiduLoginCopy,
    displayName: '百度网盘',
    loginUrl: 'https://pan.baidu.com/',
    source: CredentialSource.cookie,
    requiredCookies: const ['BDUSS'],
  ),
  LoginSpec(
    platformId: 'c139',
    copy: c139LoginCopy,
    displayName: '139 网盘',
    loginUrl: 'https://yun.139.com/m/#/login',
    source: CredentialSource.cookie,
    // 路径 A：Os_SSo_Sid + RMKEY；路径 B：authorization（网页版直接下发）
    plausible: (credential) {
      final pairs = (credential['cookie'] ?? '')
          .split(';')
          .map((e) => e.trim());
      bool has(String name) => pairs.any(
        (pair) => pair.startsWith('$name=') && pair.length > name.length + 1,
      );
      return has('authorization') || (has('Os_SSo_Sid') && has('RMKEY'));
    },
  ),
  LoginSpec(
    platformId: 'pan123',
    copy: pan123LoginCopy,
    displayName: '123 云盘',
    loginUrl: 'https://yun.123pan.cn/',
    source: CredentialSource.localStorage,
    storageKey: 'authorToken',
    kind: LoginKind.pan123,
  ),
  LoginSpec(
    platformId: 'pan115',
    copy: pan115LoginCopy,
    displayName: '115 网盘',
    loginUrl: 'https://115.com/',
    source: CredentialSource.cookie,
    requiredCookies: const ['UID', 'SEID'],
  ),
  LoginSpec(
    platformId: 'guangya',
    copy: guangyaLoginCopy,
    displayName: '光鸭云盘',
    kind: LoginKind.guangya,
    loginUrl: 'https://www.guangyapan.com',
    source: CredentialSource.localStorage,
  ),
  LoginSpec(
    platformId: 'ilanzou',
    copy: ilanzouLoginCopy,
    displayName: '蓝奏云优享版',
    kind: LoginKind.ilanzou,
    loginUrl: 'https://www.ilanzou.com',
    source: CredentialSource.localStorage,
  ),
  LoginSpec(
    platformId: 'lanzou',
    copy: lanzouLoginCopy,
    displayName: '蓝奏云',
    kind: LoginKind.lanzou,
    loginUrl: 'https://accounts.woozooo.com/account.php',
    source: CredentialSource.cookie,
    requiredCookies: const ['ylogin'],
  ),
];

/// 迅雷网页登录（从迅雷账号密码登录页内的「网页登录」进入，与 API 登录并存）
final LoginSpec xunleiWebSpec = LoginSpec(
  platformId: 'xunlei',
  displayName: '迅雷网盘',
  pageTitle: '迅雷网页登录',
  copy: xunleiWebLoginCopy,
  loginUrl: XunleiWebCredential.loginUrl,
  source: CredentialSource.localStorage,
  sampleScript: XunleiWebCredential.readScript,
  parseSample: XunleiWebCredential.parse,
  userAgent:
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
  // 落库前必须打一次真实云盘接口（登录过程中网页会写入中间态 token）
  validate: (credential) async {
    final token = credential['accessToken'] ?? '';
    if (token.isEmpty) return null;
    var deviceId = credential['deviceId'] ?? '';
    if (deviceId.isEmpty) {
      // 网页没给 device_id 时用本机指纹兜底，并写回凭据：之后 refresh_token
      // 续期必须带同一个 X-Device-Id（原版 saveWebCredential 也先定好 deviceId 再落库）。
      deviceId = XunleiApi.newDeviceId();
      credential['deviceId'] = deviceId;
    }
    final ok = await XunleiApi().verifyAccessToken(
      accessToken: token,
      device: XunleiDevice(deviceId: deviceId, peerId: '', deviceSign: ''),
      captchaToken: credential['captchaToken'] ?? '',
    );
    if (!ok) return null;
    final nickname = (credential['nickname'] ?? '').trim();
    return nickname.isEmpty ? '已登录' : nickname;
  },
);

/// 视频平台的解析器实例，仅用于视频登录态校验（不在这里发解析请求）。
final VideoParsers _videoParsers = VideoParsers();

/// 视频平台登录配置。
///
/// 平台顺序与解析器注册表一致：免登录平台在前，需要登录的三个聚在最后。
/// 小红书 / 哔哩哔哩 / Pixiv 保存前做行为校验，避免游客 Cookie 被误存成已登录账号。
List<LoginSpec> get videoLoginSpecs => [
  for (final platform in VideoPlatform.accountOrder)
    LoginSpec(
      platformId: platform.accountPlatform,
      displayName: platform.displayName,
      pageTitle: '${platform.displayName} 登录',
      copy: platform == VideoPlatform.pixiv ? pixivLoginCopy : videoLoginCopy,
      loginUrl: platform.loginUrl,
      source: CredentialSource.cookie,
      requiredCookies: [platform.cookieName],
      loginViewportWidth: platform == VideoPlatform.xhs ? 1280 : null,
      validate:
          platform == VideoPlatform.bilibili ||
              platform == VideoPlatform.xhs ||
              platform == VideoPlatform.pixiv
          ? (credential) => _videoParsers
                .of(platform)!
                .validateCookie(credential['cookie'] ?? '')
          : null,
    ),
];

List<LoginSpec> get allLoginSpecs => [...loginSpecs, ...videoLoginSpecs];

LoginSpec? loginSpecFor(String platformId) {
  for (final spec in allLoginSpecs) {
    if (spec.platformId == platformId) return spec;
  }
  return null;
}

final Dio _dio = createApiDio();

/// GET account/info → data.nickname（夸克 / UC 共用同一形态）
Future<String?> _accountInfoNickname(
  String url,
  String cookie,
  String userAgent,
) async {
  if (cookie.isEmpty) return null;
  try {
    final response = await _dio.getUri(
      Uri.parse(url),
      options: Options(headers: {'Cookie': cookie, 'User-Agent': userAgent}),
    );
    final raw = response.data;
    final json = raw is Map<String, dynamic>
        ? raw
        : raw is String
        ? jsonDecode(raw) as Map<String, dynamic>
        : null;
    if (json == null) return null;
    if (json['success'] != true) return null;
    final data = json['data'];
    if (data is! Map) return null;
    final nickname = '${data['nickname'] ?? ''}'.trim();
    return nickname.isEmpty ? null : nickname;
  } catch (_) {
    return null;
  }
}
