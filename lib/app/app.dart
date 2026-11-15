/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../data/auth/account_repository.dart';
import 'navigation/app_shell.dart';
import 'theme/app_theme.dart';

class YunXApp extends StatelessWidget {
  const YunXApp({super.key, required this.repository});

  final AccountRepository repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppInfo.displayName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(brightness: Brightness.light),
      darkTheme: buildTheme(brightness: Brightness.dark),
      themeMode: ThemeMode.system,
      builder: (context, child) {
        if (!MediaQuery.highContrastOf(context)) return child!;
        // 系统开启高对比度时切到高对比方案
        return Theme(
          data: buildTheme(
            brightness: Theme.of(context).brightness,
            contrast: AppContrast.high,
          ),
          child: child!,
        );
      },
      home: AppShell(repository: repository),
    );
  }
}
