/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/platform.dart';

const MethodChannel _systemChannel = MethodChannel('yunx/system');

/// 用系统浏览器打开外部链接（原版用 `Intent.ACTION_VIEW` 跳官网，不内嵌网页）。
Future<bool> openExternalUrl(String url) async {
  if (AppPlatform.isWindows) {
    if (!url.startsWith('http://') && !url.startsWith('https://')) return false;
    try {
      await Process.start('rundll32', [
        'url.dll,FileProtocolHandler',
        url,
      ], mode: ProcessStartMode.detached);
      return true;
    } catch (_) {
      return false;
    }
  }
  if (AppPlatform.isMacOS) {
    try {
      await Process.start('open', [url], mode: ProcessStartMode.detached);
      return true;
    } catch (_) {
      return false;
    }
  }
  try {
    final result = await _systemChannel.invokeMethod<bool>('openUrl', {
      'url': url,
    });
    return result ?? false;
  } catch (_) {
    return false;
  }
}
