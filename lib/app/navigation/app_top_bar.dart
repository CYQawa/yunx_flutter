/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../features/announcements/announcement_controller.dart';
import '../../features/announcements/announcement_list_page.dart';
import '../../ui/coming_soon.dart';
import '../../ui/transitions/yunx_open_container.dart';
import 'main_tab.dart';

/// 可折叠大标题顶栏。
///
/// 对应原版的 MediumFlexibleTopAppBar：展开时大标题，收起时变小。
/// 标题样式交给组件自己管，不要另外传 style。
SliverAppBar buildTopBar({
  required MainTab tab,
  List<Widget> actions = const [],
  int unreadAnnouncements = 0,
}) {
  return SliverAppBar.medium(
    title: Text(tab.label),
    centerTitle: false,
    actions: [
      Builder(
        builder: (context) => _announcementButton(context, unreadAnnouncements),
      ),
      ...actions,
    ],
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
    return fallbackUnread <= 0
        ? button
        : Badge.count(count: fallbackUnread, child: button);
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
          return SizedBox(
            width: 48,
            height: 48,
            child: unread <= 0
                ? button
                : Badge.count(count: unread, child: button),
          );
        },
        openBuilder: (context, action) =>
            AnnouncementListPage(controller: controller),
      );
    },
  );
}
