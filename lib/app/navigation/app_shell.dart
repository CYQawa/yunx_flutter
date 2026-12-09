/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../../data/auth/account_repository.dart';
import '../../data/auth/bookmark_repository.dart';
import '../../data/auth/xunlei_token_service.dart';
import '../../data/system/deep_links.dart';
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
  const AppShell({super.key, required this.repository, this.deepLinks});

  final AccountRepository repository;

  /// 测试可注入；正式启动使用全局 [DeepLinkService.instance]。
  final DeepLinkService? deepLinks;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  late final BookmarkRepository _bookmarks = BookmarkRepository(
    widget.repository.database,
  );

  final ValueNotifier<int> _driveRefresh = ValueNotifier<int>(0);
  final IncomingLinkController _incomingLinks = IncomingLinkController();

  late final DeepLinkService _deepLinks =
      widget.deepLinks ?? DeepLinkService.instance;
  StreamSubscription<IncomingLink>? _deepLinkSubscription;

  late final List<Widget> _pages = [
    ResolvePage(
      repository: widget.repository,
      bookmarks: _bookmarks,
      incomingLinks: _incomingLinks,
    ),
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
    unawaited(_deepLinks.start());
    _deepLinkSubscription = _deepLinks.links.listen(_onIncomingLink);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _announcements.removeListener(_onAnnouncementsChanged);
    _announcements.dispose();
    _deepLinkSubscription?.cancel();
    _incomingLinks.dispose();
    _driveRefresh.dispose();
    super.dispose();
  }

  /// 外部链接进入：先切回解析 Tab，再把文本交给解析页。
  ///
  /// 不在这里直接 push 路由：解析页可能还没完成首帧，且从结果页返回时
  /// 链接应落在主输入框，而不是叠在旧路由上。
  void _onIncomingLink(IncomingLink link) {
    if (!mounted) return;
    if (_index != MainTab.resolve.index) {
      setState(() => _index = MainTab.resolve.index);
    }
    _incomingLinks.open(link);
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
    final size = MediaQuery.sizeOf(context);
    final useRail = _useRail(size);
    final extendedRail = size.width >= 1080;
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
                      extended: extendedRail,
                      minExtendedWidth: 224,
                      labelType: extendedRail
                          ? NavigationRailLabelType.none
                          : NavigationRailLabelType.selected,
                      groupAlignment: -0.65,
                      leading: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 18, 0, 10),
                        child: _RailBrand(extended: extendedRail),
                      ),
                      trailing: extendedRail
                          ? Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Text(
                                'v${AppInfo.version}',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              ),
                            )
                          : null,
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
                    Expanded(
                      child: Center(
                        // 桌面窗口很容易被拉得很宽，正文限制在阅读舒适区；
                        // 顶栏和列表仍随内容宽度居中，不贴到屏幕两侧。
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1180),
                          child: content,
                        ),
                      ),
                    ),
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

/// 桌面侧边栏顶部的品牌区：窄栏只留图标，宽栏显示名称与副标题。
class _RailBrand extends StatelessWidget {
  const _RailBrand({required this.extended});

  final bool extended;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final icon = ClipRRect(
      borderRadius: BorderRadius.circular(11),
      child: Image.asset(
        'assets/icon/app_icon.png',
        width: 36,
        height: 36,
        fit: BoxFit.cover,
        semanticLabel: AppInfo.displayName,
      ),
    );
    if (!extended) return icon;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppInfo.name,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                AppInfo.nameEn,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
