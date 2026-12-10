/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/foundation.dart';

/// 当前运行平台。
///
/// 使用 [defaultTargetPlatform] 而不是 `Platform.isWindows`：Widget 测试可以在
/// Linux 上通过 `debugDefaultTargetPlatformOverride` 模拟 Windows 布局。
/// Linux 桌面不是本项目的发布目标，仍沿用 Android 的交互与设置项。
abstract final class AppPlatform {
  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool get isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static bool get isMacOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  /// 已适配桌面布局与桌面文件保存逻辑的平台。
  static bool get isDesktop => isWindows || isMacOS;

  /// 桌面端窗口习惯：更宽的导航栏、居中内容、键盘优先的对话框。
  static bool get usesDesktopLayout => isDesktop;

  static bool get supportsAndroidSystemSettings => isAndroid;

  static bool get supportsWebView => isAndroid || isIOS || isWindows;
}
