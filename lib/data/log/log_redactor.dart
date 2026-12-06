/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

/// 日志脱敏：URL、请求头、JSON 里的 Cookie / Token / 密码都不会原样落盘。
///
/// 对齐 Android 版 `LogRedactor`，但对排查更友好：保留 URL 的 host、path
/// 与普通查询参数，只把敏感字段的值替换成 `***`。
class LogRedactor {
  LogRedactor._();

  static final RegExp _absoluteUrl = RegExp(
    r'https?://[^\s"<>]+',
    caseSensitive: false,
  );

  static final RegExp _secretAssignment = RegExp(
    r'\b(cookie|authorization|access[_-]?token|refresh[_-]?token|'
    r'captcha[_-]?token|bduss|stoken|__puus|__pus|rmkey|signature|sign)'
    r'\b(\s*[=:]\s*)([^\s,;]+)',
    caseSensitive: false,
  );

  static const Set<String> _sensitiveKeys = {
    'auth',
    'authorization',
    'bduss',
    'cookie',
    'key',
    'passcode',
    'password',
    'passwd',
    'pwd',
    'secret',
    'session',
    'sign',
    'signature',
    'stoken',
    'ticket',
    'token',
  };

  /// URL 脱敏：保留结构，敏感 query 的值替换成 `***`。
  static String url(String? value) {
    try {
      final raw = value?.trim() ?? '';
      if (raw.isEmpty) return '<none>';
      final uri = Uri.tryParse(raw);
      if (uri == null || !uri.hasScheme) return '<invalid-url>';
      final query = <String>[];
      uri.queryParametersAll.forEach((name, values) {
        for (final item in values) {
          query.add(
            '${Uri.encodeQueryComponent(name)}='
            '${_isSensitiveKey(name) ? '***' : Uri.encodeQueryComponent(item)}',
          );
        }
      });
      return Uri(
        scheme: uri.scheme,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
        path: uri.path,
        query: query.isEmpty ? null : query.join('&'),
      ).toString();
    } catch (_) {
      return '<invalid-url>';
    }
  }

  /// 自由文本脱敏：URL 只留脱敏后的形式，`cookie=...` / `sign=...` 之类替换值。
  static String line(String value) {
    final withoutUrls = value.replaceAllMapped(
      _absoluteUrl,
      (match) => url(match.group(0)),
    );
    return withoutUrls.replaceAllMapped(
      _secretAssignment,
      (match) => '${match.group(1)}${match.group(2)}***',
    );
  }

  /// Cookie 请求头/响应头：只保留名字。
  static String cookie(String value) {
    final parts = <String>[];
    for (final part in value.split(';')) {
      final text = part.trim();
      if (text.isEmpty) continue;
      final index = text.indexOf('=');
      if (index <= 0) {
        parts.add(text);
      } else {
        parts.add('${text.substring(0, index).trim()}=***');
      }
    }
    return parts.join('; ');
  }

  /// 请求/响应头转一行文本，敏感字段脱敏。
  static String headers(Map<String, dynamic> headers) {
    if (headers.isEmpty) return '<none>';
    final entries = <String>[];
    headers.forEach((name, value) {
      final text = value is Iterable ? value.join(',') : '$value';
      final lower = name.toLowerCase();
      entries.add('$lower=${_headerValue(lower, text)}');
    });
    return entries.join(', ');
  }

  /// 任意响应体转文本并脱敏；只用于日志，不参与业务。
  ///
  /// 响应里可能出现不可 JSON 编码的对象（二进制、日期等），日志失败绝不能
  /// 把正常请求带崩，所以这里兜住所有异常。
  static String body(Object? value) {
    try {
      return _body(value);
    } catch (_) {
      return '<无法序列化的响应>';
    }
  }

  static String _body(Object? value) {
    if (value == null) return '';
    if (value is List<int>) {
      return '<binary ${value.length} bytes>';
    }
    if (value is Map || value is List) {
      return jsonEncode(_sanitizeJson(value));
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          return jsonEncode(_sanitizeJson(jsonDecode(trimmed)));
        } catch (_) {
          // 不是完整 JSON，按普通文本处理。
        }
      }
      return line(value);
    }
    return line('$value');
  }

  static String _headerValue(String name, String value) {
    final lower = name.toLowerCase();
    if (lower == 'cookie' || lower == 'set-cookie') {
      return cookie(value);
    }
    if (lower == 'authorization' ||
        lower == 'proxy-authorization' ||
        lower == 'x-api-token' ||
        lower == 'x-auth-token' ||
        lower.contains('token')) {
      return '***';
    }
    return value.length > 200 ? '${value.substring(0, 200)}…' : value;
  }

  static bool _isSensitiveKey(String key) {
    final lower = key.toLowerCase();
    if (_sensitiveKeys.contains(lower)) return true;
    return lower.contains('token') ||
        lower.contains('cookie') ||
        lower.contains('secret') ||
        lower.contains('passwd') ||
        lower.contains('password');
  }

  static Object? _sanitizeJson(Object? value) {
    if (value is Map) {
      return <String, Object?>{
        for (final entry in value.entries)
          '${entry.key}': _isSensitiveKey('${entry.key}')
              ? '***'
              : _sanitizeJson(entry.value),
      };
    }
    if (value is List) {
      return [for (final item in value) _sanitizeJson(item)];
    }
    if (value is String && value.startsWith(RegExp(r'https?://'))) {
      return url(value);
    }
    return value;
  }
}
