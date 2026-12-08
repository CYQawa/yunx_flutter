/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 视频解析共用的 JSON 取值工具。
///
/// Kotlin 原版用 `JSONObject.optString` / `optJSONObject` 等宽松取值；Dart 的
/// `Map<String, dynamic>` 没有这些方法，且服务端偶尔把数字写成字符串，所以统一收在这里，
/// 避免每个解析器各写一套容易漏掉 null 的转换。
Map<String, dynamic>? jsonMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, item) => MapEntry('$key', item));
  }
  return null;
}

List<dynamic>? jsonList(Object? value) {
  if (value is List) return value;
  return null;
}

String jsonString(Object? value) {
  if (value == null) return '';
  if (value is String) return value == 'null' ? '' : value;
  if (value is num || value is bool) return '$value';
  return '';
}

/// 读取对象字段；字段不存在、为 null 或字符串 `"null"` 时返回空串。
String jsonField(Map<String, dynamic>? map, String key) {
  if (map == null || !map.containsKey(key)) return '';
  return jsonString(map[key]);
}

/// 按候选键顺序读取第一个非空字符串（服务端 snake_case / camelCase 混用）。
String jsonFieldAny(Map<String, dynamic>? map, List<String> keys) {
  if (map == null) return '';
  for (final key in keys) {
    final value = jsonField(map, key);
    if (value.isNotEmpty) return value;
  }
  return '';
}

int jsonInt(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

int jsonFieldInt(Map<String, dynamic>? map, String key, {int fallback = 0}) {
  if (map == null) return fallback;
  return jsonInt(map[key], fallback: fallback);
}

int jsonFieldIntAny(
  Map<String, dynamic>? map,
  List<String> keys, {
  int fallback = 0,
}) {
  if (map == null) return fallback;
  for (final key in keys) {
    if (!map.containsKey(key)) continue;
    final value = jsonInt(map[key], fallback: fallback);
    if (value != fallback || map[key] != null) return value;
  }
  return fallback;
}

bool jsonBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final text = value.toLowerCase().trim();
    return text == 'true' || text == '1';
  }
  return false;
}

Map<String, dynamic>? jsonFieldMap(Map<String, dynamic>? map, String key) {
  return jsonMap(map?[key]);
}

Map<String, dynamic>? jsonFieldMapAny(
  Map<String, dynamic>? map,
  List<String> keys,
) {
  if (map == null) return null;
  for (final key in keys) {
    final value = jsonFieldMap(map, key);
    if (value != null) return value;
  }
  return null;
}

List<dynamic>? jsonFieldList(Map<String, dynamic>? map, String key) {
  return jsonList(map?[key]);
}

List<dynamic>? jsonFieldListAny(Map<String, dynamic>? map, List<String> keys) {
  if (map == null) return null;
  for (final key in keys) {
    final value = jsonFieldList(map, key);
    if (value != null) return value;
  }
  return null;
}

/// 把协议相对 / 明文 http 地址归一化，避免 Android 禁止明文导致下载直接失败。
String secureUrl(String url) {
  if (url.startsWith('//')) return 'https:$url';
  if (url.startsWith('http://')) return 'https://${url.substring(7)}';
  return url;
}

/// 微博/B站这类「http、//、裸域名」都出现的地址统一补成 https。
String httpsUrl(String url) {
  if (url.isEmpty) return '';
  if (url.startsWith('http')) return url;
  if (url.startsWith('//')) return 'https:$url';
  return 'https:$url';
}

/// Dart 没有 `substringAfter`，集中一个语义明确的 helper。
String substringAfter(String value, String separator, [String fallback = '']) {
  final index = value.indexOf(separator);
  if (index < 0) return fallback;
  return value.substring(index + separator.length);
}
