/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:media_kit/media_kit.dart';

import '../../data/log/app_log.dart';

/// media_kit 的进程级初始化。
///
/// Windows 缺少 libmpv DLL、Android ABI 不匹配等情况不能让应用启动失败：
/// 这里只记录错误，播放器页面负责把错误展示给用户。
abstract final class MediaPlayerBootstrap {
  static bool _initialized = false;
  static Object? _error;

  static bool get isReady => _initialized;
  static Object? get error => _error;

  static bool ensureInitialized() {
    if (_initialized) return true;
    try {
      MediaKit.ensureInitialized();
      _initialized = true;
      _error = null;
      return true;
    } catch (error, stack) {
      _error = error;
      AppLog.instance.error('媒体播放器初始化失败', error: error, stack: stack);
      return false;
    }
  }
}
