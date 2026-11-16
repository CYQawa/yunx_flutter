/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:dio/dio.dart';

import 'aes_ecb.dart';
import 'http_client.dart';

/// 蓝奏云优享版接口异常（文案与 Android 版 `strings_err_api2.xml` 一致）。
class ILanzouException implements Exception {
  const ILanzouException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 登录后能拿到的账号信息。
class ILanzouAccountInfo {
  const ILanzouAccountInfo({
    required this.userId,
    required this.account,
    required this.nickname,
  });

  final String userId;
  final String account;
  final String nickname;
}

/// 蓝奏云优享版 API（严格对齐 Android 版 `ILanzouApi`）。
///
/// 认证参数 `appToken` + `uuid` 走 URL query；`timestamp` 是
/// `AES/ECB/PKCS5Padding` 加密后的毫秒时间戳；`appToken` 特殊编码把 `%3A` 还原成冒号。
class ILanzouApi {
  ILanzouApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;

  static const String apiBase = 'https://apis.ilanzou.com';
  static const String webSite = 'https://www.ilanzou.com';
  static const String webUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const String devType = '6';
  static const String devModel = 'chrome';
  static const String devVersion = '125';
  static const String aesKey = 'lanZouY-disk-app';

  static const String getUuidPath = '$apiBase/unproved/getUuid';
  static const String loginPath = '$apiBase/unproved/login';
  static const String accountMapPath = '$apiBase/proved/user/account/map';

  static final RegExp _uuidPattern = RegExp(r'^[A-Za-z0-9_-]{8,128}$');
  static final RegExp _tokenPattern =
      RegExp(r'^[A-Za-z0-9._~+/=:!%&?\-]+$');

  Map<String, String> _commonHeaders({bool json = false}) => {
        'User-Agent': webUa,
        'Origin': webSite,
        'Referer': '$webSite/',
        'Accept': 'application/json, text/plain, */*',
        'Accept-Language': 'zh-CN,zh;q=0.9',
        // 该站 CDN/WAF（ESA + acw_tc）会对浏览器式请求放行、对「裸」HTTP 客户端返回空列表
        'sec-ch-ua':
            '"Google Chrome";v="131", "Chromium";v="131", "Not_A Brand";v="24"',
        'sec-ch-ua-mobile': '?0',
        'sec-ch-ua-platform': '"Windows"',
        'sec-fetch-dest': 'empty',
        'sec-fetch-mode': 'cors',
        'sec-fetch-site': 'same-site',
        if (json) 'Content-Type': 'application/json; charset=utf-8',
      };

  String _encodeToken(String value) {
    // Java URLEncoder 把 %3A 保留成 %3A，随后被替换回字面冒号
    return Uri.encodeQueryComponent(value).replaceAll('%3A', ':');
  }

  String _buildUrl({
    required String path,
    required String uuid,
    String? appToken,
    bool extra = true,
    List<(String, String)> params = const [],
  }) {
    final parts = <(String, String)>[
      ('uuid', uuid),
      ('devType', devType),
      ('devCode', uuid),
      ('devModel', devModel),
      ('devVersion', devVersion),
      ('appVersion', ''),
      ('timestamp', _timestamp()),
      if (appToken != null && appToken.isNotEmpty) ('appToken', appToken),
      if (extra) ('extra', '2'),
      ...params,
    ];
    final query = parts
        .map((entry) => '${entry.$1}=${_encodeToken(entry.$2)}')
        .join('&');
    return '$path?$query';
  }

  String _timestamp() =>
      AesEcb.encryptHex(DateTime.now().millisecondsSinceEpoch.toString(), aesKey);

  /// 获取设备标识：首次登录时生成，之后随账号一起持久化。
  Future<String> getUuid() async {
    final url = _buildUrl(path: getUuidPath, uuid: '');
    final json = await _exec(url);
    final uuid = _str(json['uuid']);
    if (!_uuidPattern.hasMatch(uuid)) {
      throw const ILanzouException('蓝奏优享未返回有效设备标识');
    }
    return uuid;
  }

  /// 账号密码登录，返回 appToken。
  Future<String> login({
    required String account,
    required String password,
    required String uuid,
  }) async {
    final name = account.trim();
    if (name.isEmpty || password.isEmpty) {
      throw const ILanzouException('请输入蓝奏优享账号和密码');
    }
    if (name.length > 254) {
      throw const ILanzouException('蓝奏优享用户名过长');
    }
    if (password.length > 256) {
      throw const ILanzouException('蓝奏优享密码过长');
    }
    final url = _buildUrl(path: loginPath, uuid: uuid);
    final json = await _execLogin(
      url,
      {'loginName': name, 'loginPwd': password},
    );
    final data = json['data'];
    final token = data is Map ? _str(data['appToken']) : '';
    if (token.length < 16 || !_tokenPattern.hasMatch(token)) {
      throw const ILanzouException('蓝奏优享未返回登录凭据，请切换网页登录');
    }
    return token;
  }

  /// 账号信息（失败返回 null，不影响登录本身）。
  Future<ILanzouAccountInfo?> fetchAccountInfo(
    String appToken,
    String uuid,
  ) async {
    try {
      final url = _buildUrl(path: accountMapPath, uuid: uuid, appToken: appToken);
      final json = await _exec(url);
      final map = json['map'];
      if (map is! Map) return null;
      var userId = _str(map['userId']);
      if (userId.isEmpty) {
        final numeric = map['userId'];
        if (numeric is num && numeric != 0) userId = '$numeric';
      }
      if (userId.isEmpty) return null;
      final nickname = _firstNonBlank([
        _str(map['nickName']),
        _str(map['nickname']),
        _str(map['account']),
      ]);
      return ILanzouAccountInfo(
        userId: userId,
        account: _str(map['account']),
        nickname: nickname.isEmpty ? '蓝奏优享用户' : nickname,
      );
    } catch (_) {
      return null;
    }
  }

  /// 执行请求并校验业务码；409 + text/html 访问验证自动重试一次。
  Future<Map<String, dynamic>> _exec(String url) async {
    try {
      return await _doExec(url);
    } on _AccessChallenge {
      try {
        return await _doExec(url);
      } on _AccessChallenge {
        throw const ILanzouException('蓝奏优享的访问验证未通过，请稍后重试或使用网页登录');
      }
    }
  }

  /// 登录专用执行：code -1/-2 统一报「登录已过期」对登录不合适，
  /// 登录失败（如「用户账号不存在」「密码错误」）要原样透出服务端 msg。
  Future<Map<String, dynamic>> _execLogin(
    String url,
    Map<String, dynamic> body,
  ) async {
    try {
      return await _doExecLogin(url, body);
    } on _AccessChallenge {
      try {
        return await _doExecLogin(url, body);
      } on _AccessChallenge {
        throw const ILanzouException('蓝奏优享的访问验证未通过，请稍后重试');
      }
    }
  }

  Future<Map<String, dynamic>> _doExecLogin(
    String url,
    Map<String, dynamic> body,
  ) async {
    final response = await _request(
      () => _dio.postUri<dynamic>(
        Uri.parse(url),
        data: jsonEncode(body),
        options: Options(
          headers: _commonHeaders(json: true),
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      ),
    );
    final status = response.statusCode ?? 0;
    final contentType = response.headers.value('content-type') ?? '';
    final raw = _text(response.data);
    final json = _tryJson(raw);

    if (status < 200 || status >= 300) {
      if (status == 409 && contentType.contains('text/html')) {
        throw _AccessChallenge();
      }
      throw ILanzouException('蓝奏优享请求失败（$status）');
    }
    if (json == null) {
      if (contentType.contains('text/html')) throw _AccessChallenge();
      throw ILanzouException('蓝奏优享请求失败（$status）');
    }
    if (_int(json['code']) != 200) {
      final message = _str(json['msg']);
      throw ILanzouException(
        message.isEmpty ? '蓝奏优享登录失败，请检查账号密码' : message,
      );
    }
    return json;
  }

  Future<Map<String, dynamic>> _doExec(String url) async {
    final response = await _request(
      () => _dio.getUri<dynamic>(
        Uri.parse(url),
        options: Options(
          headers: _commonHeaders(),
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      ),
    );
    final status = response.statusCode ?? 0;
    final contentType = response.headers.value('content-type') ?? '';
    final json = _tryJson(_text(response.data));

    if (status < 200 || status >= 300) {
      if (status == 401 || status == 403) {
        throw const ILanzouException('蓝奏优享登录已过期，请重新登录');
      }
      if (status == 409 && contentType.contains('text/html')) {
        throw _AccessChallenge();
      }
      throw ILanzouException('蓝奏优享请求失败（$status），请检查登录信息或稍后重试');
    }
    if (json == null) {
      if (contentType.contains('text/html')) throw _AccessChallenge();
      throw ILanzouException('蓝奏优享请求失败（$status），请检查登录信息或稍后重试');
    }
    final code = _int(json['code']);
    if (code != 200) {
      if (code == -1 || code == -2) {
        throw const ILanzouException('蓝奏优享登录已过期，请重新登录');
      }
      throw ILanzouException('蓝奏优享请求失败（$code），请检查登录信息或稍后重试');
    }
    return json;
  }

  Future<Response<dynamic>> _request(
    Future<Response<dynamic>> Function() send,
  ) async {
    try {
      return await send();
    } on DioException catch (error) {
      throw ILanzouException(error.message ?? '网络请求失败');
    }
  }

  static String _text(Object? data) {
    if (data is String) return data;
    if (data == null) return '';
    return jsonEncode(data);
  }

  static Map<String, dynamic>? _tryJson(String raw) {
    if (raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String _str(Object? value) => value == null ? '' : '$value'.trim();

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? -1;
  }

  static String _firstNonBlank(List<String> values) {
    for (final value in values) {
      if (value.isNotEmpty) return value;
    }
    return '';
  }
}

/// 内部信号：访问验证页
class _AccessChallenge implements Exception {
  const _AccessChallenge();
}
