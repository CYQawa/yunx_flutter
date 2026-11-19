/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../data/auth/account_repository.dart';
import '../data/settings/app_settings.dart';
import 'navigation/app_shell.dart';
import 'theme/app_theme.dart';

class YunXApp extends StatefulWidget {
  const YunXApp({super.key, required this.repository, this.settings});

  final AccountRepository repository;

  /// 测试可注入；正式启动由应用自己从数据库创建并加载。
  final AppSettings? settings;

  @override
  State<YunXApp> createState() => _YunXAppState();
}

class _YunXAppState extends State<YunXApp> {
  late final AppSettings _settings =
      widget.settings ?? AppSettings(widget.repository.database);

  @override
  void initState() {
    super.initState();
    unawaited(_settings.load());
  }

  @override
  Widget build(BuildContext context) {
    return AppSettingsScope(
      settings: _settings,
      child: MaterialApp(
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
        home: AppShell(repository: widget.repository),
      ),
    );
  }
}
