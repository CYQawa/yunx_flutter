/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

enum PreviewKind { image, text, video, audio }

abstract final class PreviewRules {
  static const _images = {
    'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif',
  };
  static const _texts = {
    'txt', 'md', 'markdown', 'json', 'xml', 'csv', 'log', 'ini', 'yaml', 'yml',
    'html', 'htm', 'css', 'js', 'ts', 'dart', 'kt', 'java', 'py', 'go', 'rs',
    'c', 'h', 'cpp', 'sh', 'conf', 'toml',
  };
  static const _videos = {
    'mp4', 'm4v', 'mkv', 'webm', 'mov', 'avi', 'flv', 'ts', 'm3u8',
    'wmv', 'rmvb', '3gp',
  };
  static const _audios = {
    'mp3', 'flac', 'm4a', 'aac', 'wav', 'ogg', 'opus', 'wma', 'ape',
  };

  static String extensionOf(String name) {
    final index = name.lastIndexOf('.');
    if (index < 0 || index == name.length - 1) return '';
    return name.substring(index + 1).toLowerCase();
  }

  static PreviewKind? kindOf(String name) {
    final ext = extensionOf(name);
    if (_images.contains(ext)) return PreviewKind.image;
    if (_videos.contains(ext)) return PreviewKind.video;
    if (_audios.contains(ext)) return PreviewKind.audio;
    if (_texts.contains(ext)) return PreviewKind.text;
    return null;
  }

  static bool canPreview(String name) => kindOf(name) != null;
}
