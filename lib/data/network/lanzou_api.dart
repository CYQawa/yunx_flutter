/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:dio/dio.dart';

import 'http_client.dart';

/// 蓝奏云接口异常（文案与 Android 版 `strings_err_api2.xml` 一致）。
class LanzouException implements Exception {
  const LanzouException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 蓝奏云原生账号密码登录（对齐 Android 版 `LanzouApi.login`）。
///
/// 流程：
/// 1. POST `accounts.woozooo.com/accounts.php`（表单 task=uselogin / username / password / ref）；
///    若返回 JS 人机校验页（`arg1` + acw_sc__v2）则本地计算 Cookie 后重试（最多 4 次）；
/// 2. 成功响应 `{zt:"1", msgs:<中转鉴权 URL>}` → GET msgs（带 Cookie、跟随跳转）下发登录 Cookie；
/// 3. 返回 `ylogin=..; ylogins=..; uag=..; phpdisk_info=..` 形式的 Cookie 串。
class LanzouApi {
  LanzouApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;

  static const String webUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const String accountsUrl = 'https://accounts.woozooo.com/accounts.php';
  static const String accountsOrigin = 'https://accounts.woozooo.com';
  static const String mydiskUrl = 'https://pc.woozooo.com/mydisk.php';
  static const String mydiskFilesUrl =
      'https://pc.woozooo.com/mydisk.php?item=files&action=index';
  static const String loginRef = 'pc.woozooo.com';

  /// 按 host 记录 Cookie（与原版 OkHttp CookieJar 的 key 规则一致）
  final Map<String, Map<String, String>> _jar = {};

  /// 账号密码登录，返回 Cookie 串。
  Future<String> login({required String account, required String password}) async {
    final name = account.trim();
    if (name.isEmpty || password.isEmpty) {
      throw const LanzouException('请输入蓝奏云账号和密码');
    }

    Future<String> postLogin() async {
      final response = await _send(
        'POST',
        Uri.parse(accountsUrl),
        form: {
          'task': 'uselogin',
          'username': name,
          'password': password,
          'ref': loginRef,
        },
        headers: {
          'User-Agent': webUa,
          'Origin': accountsOrigin,
          'Referer': '$accountsOrigin/accounts.php?action=login&ref=$loginRef',
          'X-Requested-With': 'XMLHttpRequest',
          'Accept': 'application/json, text/javascript, */*; q=0.01',
        },
      );
      return _text(response.data);
    }

    var body = await postLogin();
    var attempt = 0;
    while (attempt < 4 && body.contains('arg1=') && !body.contains('"zt"')) {
      final match =
          RegExp(r"""arg1\s*=\s*'([0-9A-Fa-f]{40})'""").firstMatch(body);
      final arg1 = match?.group(1);
      if (arg1 == null) break;
      _setCookie('accounts.woozooo.com', 'acw_sc__v2', _acwScV2(arg1));
      body = await postLogin();
      attempt++;
    }

    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {
      json = null;
    }
    if (json == null) {
      throw const LanzouException('蓝奏云登录失败，请稍后重试');
    }
    if ('${json['zt'] ?? ''}' != '1') {
      final message = '${json['msgs'] ?? ''}'.trim();
      throw LanzouException(
        message.isEmpty ? '蓝奏云登录失败，请检查账号密码' : message,
      );
    }

    final msgs = '${json['msgs'] ?? ''}'.trim();
    if (msgs.isNotEmpty) {
      // 中转鉴权：GET msgs 下发登录 Cookie（跟随跳转）
      await _send(
        'GET',
        Uri.parse(msgs),
        headers: {
          'User-Agent': webUa,
          'Referer': '$accountsOrigin/',
        },
      );
      // 再访问一次文件页：获取/固定 PHPSESSID（vei 与该会话绑定）
      await _send(
        'GET',
        Uri.parse(mydiskFilesUrl),
        headers: {
          'User-Agent': webUa,
          'Referer': mydiskUrl,
        },
      );
    }

    final pc = _jar['pc.woozooo.com'] ?? const <String, String>{};
    final cookie = pc.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');
    if (!cookie.contains('ylogin') || !cookie.contains('phpdisk_info')) {
      throw const LanzouException('蓝奏云登录未获取到有效凭据，请重试');
    }
    return cookie;
  }

  /// 发请求 + 手动跟随跳转，途中把每个响应的 Set-Cookie 收进 Cookie 罐。
  ///
  /// 用 `followRedirects: false` 是因为 Dio 跟随跳转后只暴露最后一跳的响应头，
  /// 拿不到中转鉴权那一跳下发的登录 Cookie。
  Future<Response<dynamic>> _send(
    String method,
    Uri url, {
    Map<String, String>? headers,
    Map<String, String>? form,
    int maxRedirects = 10,
  }) async {
    var current = url;
    var currentMethod = method;
    Map<String, String>? currentForm = form;
    for (var hop = 0; hop <= maxRedirects; hop++) {
      final requestHeaders = <String, String>{
        ...?headers,
        if (_cookieHeader(current.host).isNotEmpty)
          'Cookie': _cookieHeader(current.host),
      };
      final Response<dynamic> response;
      try {
        response = await _dio.request<dynamic>(
          current.toString(),
          data: currentForm,
          options: Options(
            method: currentMethod,
            headers: requestHeaders,
            contentType: currentMethod == 'POST'
                ? Headers.formUrlEncodedContentType
                : null,
            responseType: ResponseType.plain,
            followRedirects: false,
            validateStatus: (_) => true,
          ),
        );
      } on DioException catch (error) {
        throw LanzouException(error.message ?? '网络请求失败');
      }

      _storeCookies(current.host, response.headers);

      final status = response.statusCode ?? 0;
      final location = response.headers.value('location');
      final isRedirect = status == 301 ||
          status == 302 ||
          status == 303 ||
          status == 307 ||
          status == 308;
      if (!isRedirect || location == null || location.isEmpty) {
        return response;
      }
      current = current.resolve(location);
      // 301/302/303 的 POST 按浏览器行为降级为 GET
      if (currentMethod == 'POST' && status != 307 && status != 308) {
        currentMethod = 'GET';
        currentForm = null;
      }
    }
    throw const LanzouException('蓝奏页面跳转次数过多，请重新解析');
  }

  void _storeCookies(String host, Headers headers) {
    final values = headers.map['set-cookie'];
    if (values == null) return;
    for (final raw in values) {
      for (final part in raw.split(',')) {
        final pair = part.split(';').first.trim();
        final index = pair.indexOf('=');
        if (index <= 0) continue;
        final name = pair.substring(0, index).trim();
        final value = pair.substring(index + 1).trim();
        final lower = name.toLowerCase();
        if (lower == 'expires' || lower == 'path' || lower == 'domain') continue;
        _setCookie(host, name, value);
      }
    }
  }

  void _setCookie(String host, String name, String value) {
    _jar.putIfAbsent(host, () => {})[name] = value;
  }

  String _cookieHeader(String host) {
    final cookies = _jar[host];
    if (cookies == null || cookies.isEmpty) return '';
    return cookies.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');
  }

  static String _text(Object? data) {
    if (data is String) return data;
    if (data == null) return '';
    return jsonEncode(data);
  }

  /// 计算 JS 人机校验 Cookie `acw_sc__v2`（固定公开变换，仅字符串运算、不执行页面脚本）。
  static String _acwScV2(String arg1) {
    const positions = [
      15, 35, 29, 24, 33, 16, 1, 38, 10, 9, 19, 31, 40, 27, 22, 23, 25, 13, 6, 11,
      39, 18, 20, 8, 14, 21, 32, 26, 2, 30, 7, 4, 17, 5, 3, 28, 34, 37, 12, 36,
    ];
    const mask = '3000176000856006061501533003690027800375';
    final chars = List.filled(positions.length, '');
    for (var x = 0; x < arg1.length; x++) {
      for (var z = 0; z < positions.length; z++) {
        if (positions[z] == x + 1) chars[z] = arg1[x];
      }
    }
    final u = chars.join();
    final buffer = StringBuffer();
    for (var i = 0; i + 2 <= u.length && i + 2 <= mask.length; i += 2) {
      final a = int.parse(u.substring(i, i + 2), radix: 16);
      final b = int.parse(mask.substring(i, i + 2), radix: 16);
      buffer.write((a ^ b).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
