/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../features/announcements/announcement_controller.dart';
import '../../features/announcements/announcement_list_page.dart';
import '../../ui/coming_soon.dart';
import '../../ui/transitions/yunx_open_container.dart';
import 'main_tab.dart';

/// 页面顶栏。
///
/// 手机 / 平板沿用原版 MediumFlexibleTopAppBar；桌面窗口使用紧凑的固定顶栏，
/// 不再为了滚动收缩给正文让出大块高度。
SliverAppBar buildTopBar({
  required MainTab tab,
  List<Widget> actions = const [],
  int unreadAnnouncements = 0,
}) {
  final allActions = <Widget>[
    Builder(
      builder: (context) => _announcementButton(context, unreadAnnouncements),
    ),
    ...actions,
  ];
  if (AppPlatform.usesDesktopLayout) {
    return SliverAppBar(
      title: Text(tab.label),
      centerTitle: false,
      pinned: true,
      toolbarHeight: 64,
      titleSpacing: 24,
      elevation: 0,
      scrolledUnderElevation: 1,
      surfaceTintColor: Colors.transparent,
      actions: allActions,
    );
  }
  return SliverAppBar.medium(
    title: Text(tab.label),
    centerTitle: false,
    actions: allActions,
  );
}

Widget _announcementButton(BuildContext context, int fallbackUnread) {
  final controller = AnnouncementScope.maybeOf(context);
  if (controller == null) {
    final button = IconButton(
      icon: const Icon(Icons.campaign_outlined),
      tooltip: '公告',
      onPressed: () => showComingSoon(context, '公告'),
    );
    return _withUnreadBadge(button, fallbackUnread);
  }

  return AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final unread = controller.unreadCount;
      return YunXOpenContainer<void>(
        closedColor: Colors.transparent,
        openColor: Theme.of(context).colorScheme.surface,
        closedShape: const CircleBorder(),
        closedBuilder: (context, open) {
          final button = IconButton(
            icon: const Icon(Icons.campaign_outlined),
            tooltip: '公告',
            onPressed: open,
          );
          return _withUnreadBadge(button, unread);
        },
        openBuilder: (context, action) =>
            AnnouncementListPage(controller: controller),
      );
    },
  );
}

/// 未读角标。
///
/// 不用 `Badge.count` 直接包 48×48 的 IconButton：Badge 默认画在 child 边界外，
/// SliverAppBar / 状态栏边缘会把圆点裁成一条弧。这里把角标放进固定 48×48 的
/// 布局内，并给数字留足宽度，任何形态都不会超出可绘制区域。
Widget _withUnreadBadge(Widget button, int unread) {
  if (unread <= 0) return button;
  final label = unread > 99 ? '99+' : '$unread';
  return Semantics(
    label: '公告，$unread 条未读',
    child: SizedBox(
      width: 48,
      height: 48,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          button,
          Positioned(
            top: 3,
            right: 3,
            child: ExcludeSemantics(
              child: Container(
                constraints: const BoxConstraints(minWidth: 16),
                height: 16,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFFBA1A1A),
                  borderRadius: BorderRadius.all(Radius.circular(9)),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    height: 1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
