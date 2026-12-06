/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:dio/dio.dart';

import '../log/app_log.dart';
import '../log/log_redactor.dart';

/// 网盘业务请求失败时的详细日志。
///
/// 接在 `createApiDio()` 上，覆盖登录、分享解析、个人网盘、取链等全部业务接口：
/// - HTTP 非 2xx、连接失败/超时等 DioException；
/// - HTTP 200 但响应信封里带失败 code / errno / success=false 的业务失败。
///
/// 只记录失败请求，避免把正常列表请求和巨大响应刷进日志。Cookie、Token、
/// Authorization 等敏感字段统一经过 [LogRedactor] 脱敏。
class DriveNetworkLogInterceptor extends Interceptor {
  const DriveNetworkLogInterceptor();

  static const int _maxBodyChars = 4000;

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final status = response.statusCode ?? 0;
    final data = response.data;
    if (status >= 400 || isBusinessFailure(data)) {
      try {
        _logResponse(response, status);
      } catch (_) {
        // 诊断日志不能影响业务请求。
      }
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    try {
      _logError(err);
    } catch (_) {
      // 诊断日志不能影响业务请求。
    }
    handler.next(err);
  }

  void _logError(DioException err) {
    final request = err.requestOptions;
    final response = err.response;
    final buffer = StringBuffer()
      ..writeln(
        '[网盘接口] ${request.method} '
        '${LogRedactor.url(request.uri.toString())} 请求异常',
      )
      ..writeln('类型: ${err.type.name}');
    if (err.message != null && err.message!.trim().isNotEmpty) {
      buffer.writeln('错误: ${LogRedactor.line(err.message!)}');
    }
    if (response != null) {
      buffer.writeln('HTTP ${response.statusCode ?? 0}');
      final body = LogRedactor.body(response.data);
      if (body.isNotEmpty) buffer.writeln('响应: ${_clip(body)}');
      buffer.writeln('响应头: ${_headers(response.headers.map)}');
    }
    buffer.write('请求头: ${LogRedactor.headers(request.headers)}');
    AppLog.instance.error(buffer.toString().trimRight(), stack: err.stackTrace);
  }

  void _logResponse(Response<dynamic> response, int status) {
    final request = response.requestOptions;
    final buffer = StringBuffer()
      ..writeln(
        '[网盘接口] ${request.method} '
        '${LogRedactor.url(request.uri.toString())} 请求失败',
      )
      ..writeln('HTTP $status');
    final body = LogRedactor.body(response.data);
    if (body.isNotEmpty) buffer.writeln('响应: ${_clip(body)}');
    buffer
      ..writeln('响应头: ${_headers(response.headers.map)}')
      ..write('请求头: ${LogRedactor.headers(request.headers)}');
    final text = buffer.toString().trimRight();
    if (status >= 500) {
      AppLog.instance.error(text);
    } else {
      AppLog.instance.warning(text);
    }
  }

  static String _headers(Map<String, List<String>> headers) {
    if (headers.isEmpty) return '<none>';
    return LogRedactor.headers(<String, dynamic>{
      for (final entry in headers.entries) entry.key: entry.value.join(','),
    });
  }

  static String _clip(String value) => value.length <= _maxBodyChars
      ? value
      : '${value.substring(0, _maxBodyChars)}…（已截断）';

  /// 常见响应信封的业务失败判断。只认明确的失败信号，避免误报。
  static bool isBusinessFailure(Object? data) {
    if (data is! Map) return false;
    for (final key in const ['code', 'resultCode', 'errno', 'error_code']) {
      final value = data[key];
      if (value == null) continue;
      final code = int.tryParse('$value');
      if (code != null && code != 0 && code != 200) return true;
    }
    if (data['success'] == false) return true;
    if (data['state'] == false &&
        (data.containsKey('error') ||
            data.containsKey('message') ||
            data.containsKey('msg'))) {
      return true;
    }
    final status = data['status'];
    if (status is num &&
        status != 0 &&
        status != 200 &&
        (data.containsKey('message') || data.containsKey('msg'))) {
      return true;
    }
    return false;
  }
}
