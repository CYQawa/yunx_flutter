/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

/// 把用户粘贴的 Cookie 文本整理成请求头可用的 `k=v; k2=v2` 形式；整理不出来时原样返回。
///
/// 对齐 Android 版 `VideoLoginScreen.normalizePastedCookie`，兼容四种输入：
/// 1. 标准请求头 `Cookie: a=b; c=d`（带 `Cookie:` 前缀）；
/// 2. 纯 `a=b; c=d`；
/// 3. JSON 对象 `{"a":"b"}`（浏览器 Cookie 导出工具常见格式）；
/// 4. JSON 数组 `[{"name":"a","value":"b",...}]`（EditThisCookie 类插件导出格式）。
///
/// ★ JSON 必须先转成 `k=v` 再拼接：否则整段 JSON 会被塞进 Cookie 头，服务端不认，
///   校验必然失败（表现就是「Cookie 无效或已过期」）。
String normalizePastedCookie(String raw) {
  final withoutPrefix = raw
      .trim()
      .replaceFirst(RegExp(r'^cookie\s*:\s*', caseSensitive: false), '')
      .trim();
  final pairs = _cookiePairsFromJson(withoutPrefix);
  if (pairs != null && pairs.isNotEmpty) return pairs.join('; ');
  return withoutPrefix;
}

/// 尝试把 JSON 格式的 Cookie 解析成 `name=value` 列表；不是可解析的 JSON 时返回 null。
List<String>? _cookiePairsFromJson(String text) {
  final trimmed = text.trim();
  if (trimmed.startsWith('{')) {
    final decoded = _tryDecode(trimmed);
    if (decoded is! Map) return null;
    final pairs = <String>[];
    for (final entry in decoded.entries) {
      final value = _cookieScalarText(entry.value);
      if (value != null) pairs.add('${entry.key}=$value');
    }
    return pairs;
  }
  if (trimmed.startsWith('[')) {
    final decoded = _tryDecode(trimmed);
    if (decoded is! List) return null;
    final pairs = <String>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final name = '${item['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      final value = _cookieScalarText(item['value']);
      if (value != null) pairs.add('$name=$value');
    }
    return pairs;
  }
  return null;
}

Object? _tryDecode(String text) {
  try {
    return jsonDecode(text);
  } catch (_) {
    return null;
  }
}

/// Cookie 值只接受标量（字符串/数字/布尔）：null、嵌套对象、数组都跳过。
String? _cookieScalarText(Object? value) {
  if (value is String) return value;
  if (value is num) return value.toString();
  if (value is bool) return value ? 'true' : 'false';
  return null;
}
