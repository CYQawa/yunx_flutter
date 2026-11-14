/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

/// 全局动效规格。
///
/// 原版用 Material 3 Expressive 的弹簧方案，Flutter 没有等价物，
/// 这里用时长 + 曲线近似，集中一处便于整体调整风格。
///
/// 选型约定与 Android 版一致：
/// - spatial*  位移 / 尺寸 / 缩放
/// - effects*  透明度 / 颜色
/// - default   进入与常规变化；fast 退出与小范围变化
abstract final class AppMotion {
  static const Duration spatialDefault = Duration(milliseconds: 400);
  static const Duration spatialFast = Duration(milliseconds: 200);
  static const Duration effectsDefault = Duration(milliseconds: 200);
  static const Duration effectsFast = Duration(milliseconds: 100);

  static const Curve spatialCurve = Curves.easeInOutCubicEmphasized;
  static const Curve effectsCurve = Curves.easeInOut;
}
