/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/auth/account_repository.dart';
import '../../data/auth/bookmark_repository.dart';
import '../../data/auth/xunlei_token_service.dart';
import '../../features/announcements/announcement_controller.dart';
import '../../features/announcements/announcement_detail_page.dart';
import '../../features/announcements/announcement_popup.dart';
import '../../features/download/download_controller.dart';
import '../../features/download/download_page.dart';
import '../../features/drive/drive_page.dart';
import '../../features/resolve/resolve_page.dart';
import '../../features/settings/settings_page.dart';
import 'main_tab.dart';
import 'tab_switcher.dart';

/// 应用外壳：4 个主 Tab + 底部/侧边导航。
///
/// 顶栏由各页面自己提供（需要随滚动收缩），这里只管导航和全局浮按钮。
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.repository});

  final AccountRepository repository;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  late final BookmarkRepository _bookmarks = BookmarkRepository(
    widget.repository.database,
  );

  final ValueNotifier<int> _driveRefresh = ValueNotifier<int>(0);

  late final List<Widget> _pages = [
    ResolvePage(repository: widget.repository, bookmarks: _bookmarks),
    DrivePage(repository: widget.repository, refreshListenable: _driveRefresh),
    const DownloadPage(),
    SettingsPage(
      repository: widget.repository,
      onAuthImported: () => _driveRefresh.value++,
    ),
  ];

  late final XunleiTokenService _xunleiTokens = XunleiTokenService(
    widget.repository,
  );

  late final AnnouncementController _announcements = AnnouncementController(
    database: widget.repository.database,
  );

  bool _popupShowing = false;

  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _announcements.addListener(_onAnnouncementsChanged);
    unawaited(_announcements.start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _announcements.removeListener(_onAnnouncementsChanged);
    _announcements.dispose();
    _driveRefresh.dispose();
    super.dispose();
  }

  /// 启动检查完成后，如果选中了未读公告，就弹一次启动弹窗。
  /// 弹窗和详情都算已读；弹窗必须等当前帧结束再显示，避免在 build 期间弹路由。
  void _onAnnouncementsChanged() {
    final popup = _announcements.popup;
    if (popup == null || _popupShowing || !mounted) return;
    _popupShowing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _popupShowing = false;
        return;
      }
      final openDetail = await showAnnouncementPopup(context, popup);
      await _announcements.consumePopup();
      if (openDetail && mounted) {
        await Navigator.of(context)
            .push(AnnouncementDetailPage.route(_announcements, popup));
      }
      _popupShowing = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 进程长时间在后台时 access_token 可能已过期：回前台补一次临期检查，
    // 未临期不会发请求；失败不打扰用户，真正用到时再提示重新登录。
    if (state == AppLifecycleState.resumed) {
      unawaited(_xunleiTokens.refreshExpiring());
    }
  }

  /// 宽 ≥600，或者矮横屏（高 <480 且宽 > 高）时改用侧边栏
  static bool _useRail(Size size) =>
      size.width >= 600 || (size.height < 480 && size.width > size.height);

  @override
  Widget build(BuildContext context) {
    final useRail = _useRail(MediaQuery.sizeOf(context));
    final content = AppTabSwitcher(index: _index, children: _pages);

    return AnnouncementScope(
      controller: _announcements,
      child: Builder(
        builder: (context) => Scaffold(
          body: useRail
              ? Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _index,
                      onDestinationSelected: (i) => setState(() => _index = i),
                      labelType: NavigationRailLabelType.selected,
                      destinations: [
                        for (final tab in MainTab.values)
                          NavigationRailDestination(
                            icon: Icon(tab.icon),
                            selectedIcon: Icon(tab.selectedIcon),
                            label: Text(tab.label),
                          ),
                      ],
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: content),
                  ],
                )
              : content,
          floatingActionButton: _index == MainTab.download.index
              ? FloatingActionButton(
                  tooltip: '添加下载任务',
                  onPressed: () =>
                      showAddDownloadDialog(context, DownloadScope.of(context)),
                  child: const Icon(Icons.add),
                )
              : null,
          bottomNavigationBar: useRail
              ? null
              : NavigationBar(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  destinations: [
                    for (final tab in MainTab.values)
                      NavigationDestination(
                        icon: Icon(tab.icon),
                        selectedIcon: Icon(tab.selectedIcon),
                        label: tab.label,
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
