/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

/// Tab 内容区。
///
/// 所有页面常驻树上，切换时只改显隐，因此各页状态不会丢（对应原版的
/// SaveableStateHolder）。切换动画按 Tab 序号决定方向：往右切，新页从右滑入。
class AppTabSwitcher extends StatelessWidget {
  const AppTabSwitcher({
    super.key,
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // 当前页最后绘制，避免淡出中的旧页盖在新页上面。
    // 每层必须带稳定 Key：列表顺序会变，Flutter 否则按位置复用 Element，
    // 新页会直接继承旧位置的动画状态（表现为「瞬间出现、没有入场动画」）。
    final layers = <Widget>[
      for (var i = 0; i < children.length; i++)
        if (i != index)
          _TabLayer(
            key: ValueKey(i),
            active: false,
            offset: Offset(i < index ? -0.25 : 0.25, 0),
            child: children[i],
          ),
      if (index >= 0 && index < children.length)
        _TabLayer(
          key: ValueKey(index),
          active: true,
          offset: Offset.zero,
          child: children[index],
        ),
    ];

    return Stack(fit: StackFit.expand, children: layers);
  }
}

class _TabLayer extends StatelessWidget {
  const _TabLayer({
    super.key,
    required this.active,
    required this.offset,
    required this.child,
  });

  final bool active;

  /// 非活动页停留的位置（相对自身宽度的倍数）
  final Offset offset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !active,
      child: ExcludeSemantics(
        excluding: !active,
        child: AnimatedOpacity(
          opacity: active ? 1 : 0,
          duration: AppMotion.effectsDefault,
          curve: AppMotion.effectsCurve,
          child: AnimatedSlide(
            offset: active ? Offset.zero : offset,
            duration: AppMotion.spatialDefault,
            curve: AppMotion.spatialCurve,
            child: TickerMode(enabled: active, child: child),
          ),
        ),
      ),
    );
  }
}
