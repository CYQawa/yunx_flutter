/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';

/// 全局设置（对应 Android 版 SettingsRepository + ThemeController）。
///
/// 列表缩略图与 Kotlin 版使用同一个键 `cloud_thumbnails`、同样默认开启；
/// 读取完成或切换后通知界面，列表行据此决定是否发取图请求。
class AppSettings extends ChangeNotifier {
  AppSettings(this._db);

  static const cloudThumbnailsKey = 'cloud_thumbnails';
  static const onboardingShownKey = 'onboarding_shown';
  static const darkModeKey = 'dark_mode';
  static const themeColorModeKey = 'theme_color_mode';
  static const themeSeedColorKey = 'theme_seed_color';
  static const fileNameMultiLineKey = 'file_name_multi_line';
  static const appIconVariantKey = 'app_icon_variant';
  static const clipboardSuggestEnabledKey = 'clipboard_suggest_enabled';
  static const downloadThreadsKey = 'download_threads';
  static const downloadThreadsPrefix = 'download_threads_';
  static const defaultDownloadThreads = 32;
  static const maxDownloadThreads = 32;
  static const downloadThreadOptions = [1, 2, 4, 8, 16, 32];

  final AppDatabase _db;

  bool _cloudThumbnails = true;
  bool _onboardingShown = false;
  int _darkMode = 0;
  int _themeColorMode = 0;
  int _themeSeedColor = 0xFF415F91;
  bool _fileNameMultiLine = false;
  int _appIconVariant = 0;
  bool _clipboardSuggestEnabled = true;
  final Map<String, int> _downloadThreads = {};
  int _systemSeedColor = 0;
  bool _loaded = false;

  bool get cloudThumbnails => _cloudThumbnails;
  bool get onboardingShown => _onboardingShown;
  int get darkMode => _darkMode;
  int get themeColorMode => _themeColorMode;
  int get themeSeedColor => _themeSeedColor;
  bool get fileNameMultiLine => _fileNameMultiLine;
  int get appIconVariant => _appIconVariant;
  bool get clipboardSuggestEnabled => _clipboardSuggestEnabled;

  /// 按平台读取下载线程数；空平台代表手动添加任务。
  int downloadThreadsFor(String platform) {
    final key = platform.trim().toLowerCase();
    if (key == 'xunlei') return 8;
    return (_downloadThreads[key] ??
            _downloadThreads[''] ??
            defaultDownloadThreads)
        .clamp(1, maxDownloadThreads)
        .toInt();
  }

  /// Android 12+ 系统壁纸取色；0 表示不可用。
  int get systemSeedColor => _systemSeedColor;
  bool get loaded => _loaded;

  Future<void> load() async {
    try {
      final rows = await _db.select(_db.settings).get();
      final values = <String, String>{
        for (final row in rows) row.key: row.value,
      };
      _cloudThumbnails = values[cloudThumbnailsKey] != 'false';
      _onboardingShown = values[onboardingShownKey] == 'true';
      _darkMode = int.tryParse(values[darkModeKey] ?? '') ?? 0;
      _themeColorMode = int.tryParse(values[themeColorModeKey] ?? '') ?? 0;
      _themeSeedColor =
          int.tryParse(values[themeSeedColorKey] ?? '') ?? 0xFF415F91;
      _fileNameMultiLine = values[fileNameMultiLineKey] == 'true';
      _appIconVariant = int.tryParse(values[appIconVariantKey] ?? '') ?? 0;
      _clipboardSuggestEnabled = values[clipboardSuggestEnabledKey] != 'false';
      _downloadThreads.clear();
      for (final entry in values.entries) {
        if (entry.key != downloadThreadsKey &&
            !entry.key.startsWith(downloadThreadsPrefix)) {
          continue;
        }
        final value = int.tryParse(entry.value);
        if (value == null) continue;
        final platform = entry.key == downloadThreadsKey
            ? ''
            : entry.key.substring(downloadThreadsPrefix.length);
        if (platform == 'xunlei') continue;
        _downloadThreads[platform] = value.clamp(1, maxDownloadThreads).toInt();
      }
      if (_darkMode < 0 || _darkMode > 2) _darkMode = 0;
      if (_themeColorMode < 0 || _themeColorMode > 2) _themeColorMode = 0;
      if (_appIconVariant != 0 && _appIconVariant != 1) _appIconVariant = 0;
    } catch (_) {
      // 设置读失败时保持默认值，不阻断启动
    }
    _loaded = true;
    notifyListeners();
    unawaited(_loadSystemAccent());
  }

  Future<void> _loadSystemAccent() async {
    if (Platform.environment['FLUTTER_TEST'] == 'true') return;
    try {
      final accent = await const MethodChannel('yunx/system')
          .invokeMethod<int>('systemAccentColor');
      if (accent != null && accent != _systemSeedColor) {
        _systemSeedColor = accent;
        notifyListeners();
      }
    } catch (_) {
      _systemSeedColor = 0;
    }
  }

  Future<void> setCloudThumbnails(bool value) async {
    if (_cloudThumbnails == value) return;
    _cloudThumbnails = value;
    notifyListeners();
    await _write(cloudThumbnailsKey, value ? 'true' : 'false');
  }

  Future<void> setOnboardingShown(bool value) async {
    if (_onboardingShown == value) return;
    _onboardingShown = value;
    notifyListeners();
    await _write(onboardingShownKey, value ? 'true' : 'false');
  }

  Future<void> setDarkMode(int value) async {
    final next = value.clamp(0, 2).toInt();
    if (_darkMode == next) return;
    _darkMode = next;
    notifyListeners();
    await _write(darkModeKey, '$next');
  }

  Future<void> setThemeColorMode(int value) async {
    final next = value.clamp(0, 2).toInt();
    if (_themeColorMode == next) return;
    _themeColorMode = next;
    notifyListeners();
    await _write(themeColorModeKey, '$next');
  }

  Future<void> setThemeSeedColor(int value) async {
    if (_themeSeedColor == value && _themeColorMode == 2) return;
    _themeSeedColor = value;
    _themeColorMode = 2;
    notifyListeners();
    await _write(themeSeedColorKey, '$value');
    await _write(themeColorModeKey, '2');
  }

  Future<void> setFileNameMultiLine(bool value) async {
    if (_fileNameMultiLine == value) return;
    _fileNameMultiLine = value;
    notifyListeners();
    await _write(fileNameMultiLineKey, value ? 'true' : 'false');
  }

  Future<void> setAppIconVariant(int value) async {
    final next = value == 1 ? 1 : 0;
    if (_appIconVariant == next) return;
    _appIconVariant = next;
    notifyListeners();
    await _write(appIconVariantKey, '$next');
  }

  Future<void> setClipboardSuggestEnabled(bool value) async {
    if (_clipboardSuggestEnabled == value) return;
    _clipboardSuggestEnabled = value;
    notifyListeners();
    await _write(clipboardSuggestEnabledKey, value ? 'true' : 'false');
  }

  Future<void> setDownloadThreads(String platform, int value) async {
    final key = platform.trim().toLowerCase();
    if (key == 'xunlei') return;
    final next = value.clamp(1, maxDownloadThreads).toInt();
    if ((_downloadThreads[key] ?? defaultDownloadThreads) == next) return;
    _downloadThreads[key] = next;
    notifyListeners();
    await _write(
      key.isEmpty ? downloadThreadsKey : '$downloadThreadsPrefix$key',
      '$next',
    );
  }

  Future<void> _write(String key, String value) async {
    try {
      await _db
          .into(_db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(key: key, value: value),
          );
    } catch (_) {
      // 持久化失败时保持本次运行态设置，下次启动回落到旧值
    }
  }
}

/// 把 [AppSettings] 暴露给整棵 MaterialApp（含弹窗路由）。
class AppSettingsScope extends InheritedNotifier<AppSettings> {
  const AppSettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);

  static AppSettings? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AppSettingsScope>()
        ?.notifier;
  }

  static AppSettings of(BuildContext context) {
    final settings = maybeOf(context);
    assert(settings != null, 'AppSettingsScope 未挂载');
    return settings!;
  }
}
