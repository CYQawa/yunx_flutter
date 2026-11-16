/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';

const MethodChannel _systemChannel = MethodChannel('yunx/system');

/// 用系统浏览器打开外部链接（原版用 `Intent.ACTION_VIEW` 跳官网，不内嵌网页）。
Future<bool> openExternalUrl(String url) async {
  try {
    final result = await _systemChannel.invokeMethod<bool>('openUrl', {'url': url});
    return result ?? false;
  } catch (_) {
    return false;
  }
}
