/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../data/auth/account_repository.dart';
import '../../features/download/download_page.dart';
import '../../features/drive/drive_page.dart';
import '../../features/resolve/resolve_page.dart';
import '../../features/settings/settings_page.dart';
import '../../ui/coming_soon.dart';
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

class _AppShellState extends State<AppShell> {
  late final List<Widget> _pages = [
    const ResolvePage(),
    DrivePage(repository: widget.repository),
    const DownloadPage(),
    const SettingsPage(),
  ];

  int _index = 0;

  /// 宽 ≥600，或者矮横屏（高 <480 且宽 > 高）时改用侧边栏
  static bool _useRail(Size size) =>
      size.width >= 600 || (size.height < 480 && size.width > size.height);

  @override
  Widget build(BuildContext context) {
    final useRail = _useRail(MediaQuery.sizeOf(context));
    final content = AppTabSwitcher(index: _index, children: _pages);

    return Scaffold(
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
              onPressed: () => showComingSoon(context, '添加下载任务'),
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
    );
  }
}
