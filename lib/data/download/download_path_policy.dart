/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:path/path.dart' as p;

/// 下载文件的相对路径。
///
/// 文件夹下载时任务名形如 `相册/2024/a.jpg`：保存、引擎落盘和下载页分组都依赖
/// 这里的目录与文件名拆分。
class DownloadPath {
  const DownloadPath({required this.directory, required this.fileName});

  /// 相对目录，空串表示下载目录根。
  final String directory;

  /// 纯文件名，不含 `/`。
  final String fileName;

  String get relativePath =>
      directory.isEmpty ? fileName : '$directory/$fileName';
}

abstract final class DownloadPathPolicy {
  static const maxNameLength = 120;
  static const maxDepth = 32;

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

  /// 把任务名拆成安全的「相对目录 + 纯文件名」。
  ///
  /// 文件夹下载时 `path` 形如 `相册/2024/a.jpg`。绝对路径、`.`/`..`、
  /// 空路径都会退化成单个文件名，避免写到下载目录之外。
  static DownloadPath splitRelative(String path, {String fallback = '下载文件'}) {
    final normalized = path.replaceAll('\\', '/').trim();
    final parts = [
      for (final part in normalized.split('/'))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    final unsafe =
        normalized.startsWith('/') ||
        parts.isEmpty ||
        parts.any((part) => part == '.' || part == '..');
    if (unsafe) {
      final raw = parts.isEmpty ? fallback : parts.last;
      return DownloadPath(
        directory: '',
        fileName: sanitizeName(raw, fallback: fallback),
      );
    }
    // 以 '/' 结尾表示只给了目录：最后一段是目录名，文件名用 fallback。
    final missingName = normalized.endsWith('/');
    final rawName = missingName ? '' : parts.last;
    final rawDirectory = missingName
        ? parts
        : parts.sublist(0, parts.length - 1);
    final directory = rawDirectory
        .take(maxDepth)
        .map((part) => sanitizeName(part, fallback: '文件夹'))
        .join('/');
    return DownloadPath(
      directory: directory,
      fileName: sanitizeName(rawName, fallback: fallback),
    );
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
