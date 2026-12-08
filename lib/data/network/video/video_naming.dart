/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../../download/download_path_policy.dart';

/// 视频媒体的文件命名。
///
/// 与 Kotlin 原版一致：先清洗文件系统非法字符，再截断到 80 个字符；
/// 标题为空时使用「平台_id」兜底。批量下载的文件夹名同样走这里。
String videoFileBase(String title, String fallback) {
  final cleaned = DownloadPathPolicy.sanitizeName(title, fallback: '');
  final truncated = cleaned.length > 80 ? cleaned.substring(0, 80) : cleaned;
  return truncated.isEmpty ? fallback : truncated;
}

/// 从图片地址猜扩展名（抖音图集是 webp，不能一律当 jpg）。
String videoImageExtension(String url) {
  final path = url.split('?').first;
  final lower = path.toLowerCase();
  if (lower.endsWith('.webp')) return 'webp';
  if (lower.endsWith('.png')) return 'png';
  if (lower.endsWith('.gif')) return 'gif';
  if (lower.endsWith('.jpeg') || lower.endsWith('.jpg')) return 'jpg';
  return 'jpg';
}

/// 取 URL 路径的最后一段扩展名；Pixiv 原图有 jpg / png / gif。
String videoExtensionOf(String url, {String fallback = 'jpg'}) {
  final path = url.split('?').first;
  final name = path.split('/').last;
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) return fallback;
  final ext = name.substring(dot + 1).toLowerCase();
  if (ext.isEmpty || ext.length > 4) return fallback;
  return ext;
}
