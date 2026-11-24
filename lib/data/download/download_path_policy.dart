/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:path/path.dart' as p;

abstract final class DownloadPathPolicy {
  static const maxNameLength = 120;

  /// 清洗文件名。拒绝绝对路径和 `.`/`..`，替换文件系统非法字符。
  static String sanitizeName(String input, {String fallback = '下载文件'}) {
    var name = input.replaceAll(RegExp(r'[\x00-\x1f\\/:*?"<>|]'), '_').trim();
    if (name.isEmpty || name == '.' || name == '..') name = fallback;
    if (name.length > maxNameLength) {
      final ext = p.extension(name);
      final keep = (maxNameLength - ext.length).clamp(1, maxNameLength);
      name = '${name.substring(0, keep)}$ext';
    }
    return name;
  }

  static String uniqueName(
    String wanted,
    Iterable<String> existing, {
    String fallback = '下载文件',
  }) {
    final base = sanitizeName(wanted, fallback: fallback);
    final lower = existing.map((e) => e.toLowerCase()).toSet();
    if (!lower.contains(base.toLowerCase())) return base;
    final ext = p.extension(base);
    final stem = p.basenameWithoutExtension(base);
    for (var i = 1; i < 10000; i++) {
      final candidate = '$stem ($i)$ext';
      if (!lower.contains(candidate.toLowerCase())) return candidate;
    }
    return '$stem (${DateTime.now().millisecondsSinceEpoch})$ext';
  }
}
