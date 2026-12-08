/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../http_client.dart';
import 'video_json.dart';
import 'video_models.dart';

/// 一次请求的原始响应。
class VideoRawResponse {
  const VideoRawResponse({
    required this.status,
    required this.body,
    required this.headers,
    required this.finalUrl,
  });

  final int status;
  final String body;

  /// 大小写不敏感的头查询；原始响应保留同名多值（Set-Cookie 需要）。
  final Map<String, List<String>> headers;
  final String finalUrl;

  String? header(String name) {
    final values = headerValues(name);
    return values.isEmpty ? null : values.first;
  }

  List<String> headerValues(String name) {
    final lower = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == lower) return entry.value;
    }
    return const [];
  }
}

/// 视频解析各平台共用的 HTTP 工具。
///
/// - 统一走 [createApiDio]（与网盘相同的超时、代理与脱敏日志）；
/// - 把 HTTP 状态码翻译成 [VideoParseException]；
/// - 提供短链展开、HTML 内嵌 JSON 提取、明文直链升级等原版同款工具。
class VideoHttp {
  VideoHttp({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;

  static const String uaChrome =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static const String uaIphone =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 '
      'Mobile/15E148 Safari/604.1';

  Future<VideoRawResponse> request(
    String url, {
    String method = 'GET',
    Map<String, String> headers = const {},
    String? body,
    String? contentType,
    bool followRedirects = true,
  }) async {
    final Response<String> response;
    try {
      response = await _dio.request<String>(
        url,
        data: body,
        options: Options(
          method: method.toUpperCase(),
          headers: headers,
          contentType: contentType,
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
          followRedirects: followRedirects,
        ),
      );
    } on DioException catch (error) {
      final raw = error.response;
      if (raw != null) {
        return _toRaw(raw);
      }
      throw VideoParseException(
        VideoParseErrorKind.network,
        '网络请求失败，请检查网络后重试',
        cause: error,
      );
    } catch (error) {
      throw VideoParseException(
        VideoParseErrorKind.network,
        '网络请求失败，请检查网络后重试',
        cause: error,
      );
    }
    return _toRaw(response);
  }

  VideoRawResponse _toRaw(Response<dynamic> response) {
    final rawData = response.data;
    final body = rawData is String
        ? rawData
        : (rawData == null ? '' : '$rawData');
    final headers = <String, List<String>>{};
    response.headers.map.forEach((key, value) {
      headers[key] = List<String>.unmodifiable(value);
    });
    return VideoRawResponse(
      status: response.statusCode ?? 0,
      body: body,
      headers: headers,
      finalUrl: response.realUri.toString(),
    );
  }

  /// 断言请求成功；失败按状态码分类。
  void requireSuccess(VideoRawResponse response, String what) {
    if (response.status >= 200 && response.status <= 299) return;
    throw switch (response.status) {
      403 || 418 || 429 => VideoParseException(
        VideoParseErrorKind.blocked,
        '$what时被平台风控拦截（HTTP ${response.status}），请稍后重试',
      ),
      404 || 410 => VideoParseException(
        VideoParseErrorKind.notFound,
        '$what失败：内容不存在或已删除（HTTP ${response.status}）',
      ),
      _ => VideoParseException(
        VideoParseErrorKind.unknown,
        '$what失败（HTTP ${response.status}）',
      ),
    };
  }

  Future<String> getText(
    String url, {
    Map<String, String> headers = const {},
    String what = '解析',
  }) async {
    final response = await request(url, headers: headers);
    requireSuccess(response, what);
    return response.body;
  }

  Future<Map<String, dynamic>> getJson(
    String url, {
    Map<String, String> headers = const {},
    String what = '解析',
  }) async {
    final text = await getText(url, headers: headers, what: what);
    final decoded = _decodeJson(text, what);
    return decoded;
  }

  Map<String, dynamic> _decodeJson(String text, String what) {
    try {
      final decoded = jsonDecode(text);
      final map = jsonMap(decoded);
      if (map != null) return map;
    } on FormatException {
      // 统一在下面转成面向用户的解析异常
    }
    throw VideoParseException(
      VideoParseErrorKind.unknown,
      '$what返回的数据不是有效 JSON',
    );
  }

  /// POST 表单并断言成功。表单字段按 `application/x-www-form-urlencoded` 编码。
  Future<String> postForm(
    String url,
    Map<String, String> form, {
    Map<String, String> headers = const {},
    String what = '解析',
  }) async {
    final encoded = form.entries
        .map(
          (entry) =>
              '${Uri.encodeQueryComponent(entry.key)}='
              '${Uri.encodeQueryComponent(entry.value)}',
        )
        .join('&');
    final response = await request(
      url,
      method: 'POST',
      headers: headers,
      body: encoded,
      contentType: 'application/x-www-form-urlencoded',
    );
    requireSuccess(response, what);
    return response.body;
  }

  /// 展开一次重定向；拿不到 Location 时返回 null。
  Future<String?> expandRedirect(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    final response = await request(
      url,
      headers: headers,
      followRedirects: false,
    );
    if (response.status >= 300 && response.status <= 399) {
      final location = response.header('Location')?.trim() ?? '';
      if (location.isNotEmpty) {
        return Uri.tryParse(url)?.resolve(location).toString() ?? location;
      }
    }
    if (response.finalUrl != url) return response.finalUrl;
    return null;
  }

  /// 从 HTML 里抠出形如 `window.XXX = {...}</script>` 的内嵌 JSON 文本。
  String? extractInlineJson(
    String html,
    String key, {
    String stopAt = '</script>',
  }) {
    final pattern = RegExp(
      '${RegExp.escape(key)}\\s*=\\s*(.*?)${RegExp.escape(stopAt)}',
      dotAll: true,
    );
    final value = pattern.firstMatch(html)?.group(1)?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  /// 把 `\\"` 还原成 `"`，把 `\\/` 还原成 `/`（AcFun 内嵌 JSON 会被转义两层）。
  String unescapeQuotes(String text) {
    return text.replaceAll(r'\"', '"').replaceAll(r'\\/', '/');
  }
}
