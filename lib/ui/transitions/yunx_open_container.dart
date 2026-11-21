/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:animations/animations.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';

/// 与 Kotlin 版 `SharedTransitionLayout` 对应的容器形变。
///
/// Compose 的 `sharedBounds(ResizeMode.RemeasureToBounds)` 在 Flutter 中
/// 最接近的实现是 Material container transform：源控件尺寸/圆角连续
/// 变化到目标页，而不是 Hero 的缩放。
class YunXOpenContainer<T extends Object?> extends StatelessWidget {
  const YunXOpenContainer({
    super.key,
    required this.closedBuilder,
    required this.openBuilder,
    this.closedShape,
    this.closedColor,
    this.openColor,
    this.closedElevation = 0,
    this.openElevation = 0,
    this.onClosed,
    this.useRootNavigator = false,
  });

  final CloseContainerBuilder closedBuilder;
  final OpenContainerBuilder<T> openBuilder;
  final ShapeBorder? closedShape;
  final Color? closedColor;
  final Color? openColor;
  final double closedElevation;
  final double openElevation;
  final ClosedCallback<T?>? onClosed;
  final bool useRootNavigator;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final open = openColor ?? scheme.surface;
    return OpenContainer<T>(
      transitionDuration: const Duration(milliseconds: 300),
      transitionType: ContainerTransitionType.fade,
      closedColor: closedColor ?? scheme.surfaceContainerLow,
      middleColor: Color.lerp(
        closedColor ?? scheme.surfaceContainerLow,
        open,
        0.5,
      ),
      openColor: open,
      closedElevation: closedElevation,
      openElevation: openElevation,
      closedShape:
          closedShape ??
          RoundedRectangleBorder(borderRadius: AppShapes.of(context).large),
      openShape: const RoundedRectangleBorder(),
      tappable: false,
      useRootNavigator: useRootNavigator,
      onClosed: onClosed,
      closedBuilder: closedBuilder,
      openBuilder: openBuilder,
    );
  }
}
