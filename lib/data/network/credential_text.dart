/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

/// 网页或手动粘贴可能带 JSON 引号，例如 `"token"` / `%22token%22`。
/// 认证值只接受裸字符串，避免把引号一起放进 Authorization 头。
String normalizeCredentialValue(String raw) {
  var text = raw.trim();
  if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is String) {
        text = decoded;
      } else {
        text = text.substring(1, text.length - 1);
      }
    } on FormatException {
      text = text.substring(1, text.length - 1);
    }
  }
  return text.trim();
}
