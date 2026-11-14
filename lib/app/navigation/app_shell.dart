/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../features/download/download_page.dart';
import '../../features/drive/drive_page.dart';
import '../../features/resolve/resolve_page.dart';
import '../../features/settings/settings_page.dart';
import 'main_tab.dart';
import 'tab_switcher.dart';

/// 应用外壳：顶部标题 + 4 个主 Tab。
///
/// 窄屏用底部导航条，宽屏（或矮横屏）换成侧边导航栏，与 Android 版一致。
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const List<Widget> _pages = [
    ResolvePage(),
    DrivePage(),
    DownloadPage(),
    SettingsPage(),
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
      appBar: AppBar(
        title: Text(MainTab.values[_index].label),
        centerTitle: false,
      ),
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
