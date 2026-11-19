/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 夸克 / UC 的会话 Cookie 工具：只合并 `__puus` / `__pus`。
const _trackedCookies = {'__puus', '__pus'};

String mergeSessionCookies(String original, List<String> setCookies) {
  var cookie = original;
  for (final raw in setCookies) {
    final pair = raw.split(';').first.trim();
    final index = pair.indexOf('=');
    if (index <= 0) continue;
    final name = pair.substring(0, index);
    if (!_trackedCookies.contains(name)) continue;
    cookie = _setOrReplace(cookie, name, pair.substring(index + 1));
  }
  return cookie;
}

/// 去掉 `__puus`：服务端看到缺失会重新下发，用于刷新会话。
String withoutPuus(String cookie) => cookie
    .split(';')
    .map((part) => part.trim())
    .where((part) => part.isNotEmpty && !part.startsWith('__puus='))
    .join('; ');

String _setOrReplace(String cookie, String name, String value) {
  final parts = cookie
      .split(';')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  final index = parts.indexWhere((part) => part.startsWith('$name='));
  final pair = '$name=$value';
  if (index >= 0) {
    parts[index] = pair;
  } else {
    parts.add(pair);
  }
  return parts.join('; ');
}
