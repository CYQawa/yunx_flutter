/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../data/auth/account_repository.dart';
import '../data/download/download_repository.dart';
import '../data/settings/app_settings.dart';
import '../features/download/download_controller.dart';
import '../features/onboarding/onboarding_page.dart';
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

  late final DownloadController _downloads = DownloadController(
    repository: DownloadRepository(widget.repository.database),
    settings: _settings,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_settings.load());
    unawaited(_downloads.start());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_downloads.warmUp());
    });
  }

  @override
  void dispose() {
    _downloads.dispose();
    super.dispose();
  }

  ThemeMode get _themeMode => switch (_settings.darkMode) {
    1 => ThemeMode.light,
    2 => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  Color? get _seedColor {
    if (_settings.themeColorMode == 2) return Color(_settings.themeSeedColor);
    if (_settings.themeColorMode == 0 && _settings.systemSeedColor != 0) {
      return Color(_settings.systemSeedColor);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return AppSettingsScope(
      settings: _settings,
      child: DownloadScope(
        controller: _downloads,
        child: AnimatedBuilder(
          animation: _settings,
          builder: (context, _) {
            return MaterialApp(
              title: AppInfo.displayName,
              debugShowCheckedModeBanner: false,
              theme: buildTheme(brightness: Brightness.light, seed: _seedColor),
              darkTheme: buildTheme(
                brightness: Brightness.dark,
                seed: _seedColor,
              ),
              themeMode: _themeMode,
              builder: (context, child) {
                final effectiveTheme = Theme.of(context);
                Widget content = child!;
                if (MediaQuery.highContrastOf(context)) {
                  // 系统开启高对比度时切到高对比方案
                  content = Theme(
                    data: buildTheme(
                      brightness: effectiveTheme.brightness,
                      contrast: AppContrast.high,
                      seed: _seedColor,
                    ),
                    child: content,
                  );
                }
                // 显式接管系统栏，避免部分安卓设备把状态栏留给启动主题的黑色背景。
                // 放在 MaterialApp.builder 最外层，路由切换时也不会回落到 AppBar 默认值。
                return AnnotatedRegion<SystemUiOverlayStyle>(
                  value: systemBarStyleFor(effectiveTheme.brightness),
                  child: content,
                );
              },
              home: _RootGate(
                repository: widget.repository,
                settings: _settings,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 首启欢迎页与主界面之间的闸门。
///
/// 设置读取完成前不闪主界面；DB 中 onboarding_shown=true 后直接进 AppShell。
/// 设置页“重新预览欢迎界面”把该值写回 false，这里会立即切回欢迎页。
class _RootGate extends StatelessWidget {
  const _RootGate({required this.repository, required this.settings});

  final AccountRepository repository;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) {
        if (!settings.loaded) {
          return ColoredBox(
            color: Theme.of(context).colorScheme.surface,
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        if (!settings.onboardingShown) {
          return OnboardingPage(
            key: const ValueKey('onboarding'),
            onFinish: () async {
              await settings.setOnboardingShown(true);
            },
          );
        }
        return AppShell(repository: repository);
      },
    );
  }
}
