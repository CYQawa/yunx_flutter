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
import '../network/network_tls.dart';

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
  static const defaultDownloadThreads = 8;
  static const maxDownloadThreads = 512;
  static const downloadThreadOptions = <int>[
    1,
    2,
    4,
    8,
    16,
    32,
    64,
    128,
    256,
    512,
  ];
  static const maxConcurrentDownloadsKey = 'max_concurrent_downloads';
  static const defaultMaxConcurrentDownloads = 3;
  static const maxConcurrentDownloadOptions = <int>[1, 2, 3, 5, 8];
  static const notificationShowSpeedKey = 'notification_show_speed';
  static const keepDownloadWhenLockedKey = 'keep_download_when_locked';
  static const downloadDirectoryUriKey = 'download_directory_uri';
  static const downloadDirectoryNameKey = 'download_directory_name';
  static const openFolderAfterDownloadKey = 'open_folder_after_download';
  static const driveOrderKey = 'drive_order';
  static const hideUnloggedDrivesKey = 'hide_unlogged_drives';
  static const ignoreSslCertKey = 'ignore_ssl_cert';

  final AppDatabase _db;

  bool _cloudThumbnails = true;
  bool _onboardingShown = false;
  int _darkMode = 0;
  int _themeColorMode = 0;
  int _themeSeedColor = 0xFF415F91;
  bool _fileNameMultiLine = false;
  int _appIconVariant = 0;
  bool _clipboardSuggestEnabled = true;
  int _maxConcurrentDownloads = defaultMaxConcurrentDownloads;
  bool _notificationShowSpeed = true;
  bool _keepDownloadWhenLocked = true;
  int _downloadThreads = defaultDownloadThreads;
  final Map<String, int> _platformDownloadThreads = <String, int>{};
  String _downloadDirectoryUri = '';
  String _downloadDirectoryName = 'Download';
  bool _openFolderAfterDownload = false;
  List<String> _driveOrder = const <String>[];
  bool _hideUnloggedDrives = false;
  bool _ignoreSslCert = false;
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
  int get maxConcurrentDownloads => _maxConcurrentDownloads;
  bool get notificationShowSpeed => _notificationShowSpeed;
  bool get keepDownloadWhenLocked => _keepDownloadWhenLocked;
  int get downloadThreads => _downloadThreads;
  String get downloadDirectoryUri => _downloadDirectoryUri;
  String get downloadDirectoryName => _downloadDirectoryName;
  bool get hasCustomDownloadDirectory => _downloadDirectoryUri.isNotEmpty;
  bool get openFolderAfterDownload => _openFolderAfterDownload;
  List<String> get driveOrder => _driveOrder;
  bool get hideUnloggedDrives => _hideUnloggedDrives;
  bool get ignoreSslCert => _ignoreSslCert;

  int downloadThreadsFor(String platform) =>
      _platformDownloadThreads[platform] ?? _downloadThreads;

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
      _maxConcurrentDownloads =
          int.tryParse(values[maxConcurrentDownloadsKey] ?? '') ??
          defaultMaxConcurrentDownloads;
      _notificationShowSpeed = values[notificationShowSpeedKey] != 'false';
      _keepDownloadWhenLocked = values[keepDownloadWhenLockedKey] != 'false';
      _downloadThreads = _parseThreads(values[downloadThreadsKey]);
      _downloadDirectoryUri = values[downloadDirectoryUriKey] ?? '';
      _openFolderAfterDownload = values[openFolderAfterDownloadKey] == 'true';
      _driveOrder = (values[driveOrderKey] ?? '')
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
      _hideUnloggedDrives = values[hideUnloggedDrivesKey] == 'true';
      _ignoreSslCert = values[ignoreSslCertKey] == 'true';
      final directoryName = values[downloadDirectoryNameKey] ?? '';
      _downloadDirectoryName = directoryName.isEmpty
          ? 'Download'
          : directoryName;
      _platformDownloadThreads
        ..clear()
        ..addEntries(
          values.entries
              .where((e) => e.key.startsWith(downloadThreadsPrefix))
              .map(
                (e) => MapEntry(
                  e.key.substring(downloadThreadsPrefix.length),
                  _parseThreads(e.value),
                ),
              ),
        );
      if (_darkMode < 0 || _darkMode > 2) _darkMode = 0;
      if (_themeColorMode < 0 || _themeColorMode > 2) _themeColorMode = 0;
      if (_appIconVariant != 0 && _appIconVariant != 1) _appIconVariant = 0;
      if (!maxConcurrentDownloadOptions.contains(_maxConcurrentDownloads)) {
        _maxConcurrentDownloads = defaultMaxConcurrentDownloads;
      }
    } catch (_) {
      // 设置读失败时保持默认值，不阻断启动
    }
    NetworkTls.allowBadCertificates = _ignoreSslCert;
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

  static int _parseThreads(String? raw) {
    final value = int.tryParse(raw ?? '') ?? defaultDownloadThreads;
    if (value < 1) return 1;
    if (value > maxDownloadThreads) return maxDownloadThreads;
    return value;
  }

  Future<void> setMaxConcurrentDownloads(int value) async {
    final next = value.clamp(1, 8).toInt();
    if (_maxConcurrentDownloads == next) return;
    _maxConcurrentDownloads = next;
    notifyListeners();
    await _write(maxConcurrentDownloadsKey, '$next');
  }

  Future<void> setNotificationShowSpeed(bool value) async {
    if (_notificationShowSpeed == value) return;
    _notificationShowSpeed = value;
    notifyListeners();
    await _write(notificationShowSpeedKey, value ? 'true' : 'false');
  }

  Future<void> setKeepDownloadWhenLocked(bool value) async {
    if (_keepDownloadWhenLocked == value) return;
    _keepDownloadWhenLocked = value;
    notifyListeners();
    await _write(keepDownloadWhenLockedKey, value ? 'true' : 'false');
  }

  Future<void> setDownloadThreads(String? platform, int value) async {
    final next = value.clamp(1, maxDownloadThreads).toInt();
    if (platform == null || platform.isEmpty) {
      if (_downloadThreads == next) return;
      _downloadThreads = next;
      notifyListeners();
      await _write(downloadThreadsKey, '$next');
      return;
    }
    if (_platformDownloadThreads[platform] == next) return;
    _platformDownloadThreads[platform] = next;
    notifyListeners();
    await _write('$downloadThreadsPrefix$platform', '$next');
  }

  Future<void> setDownloadDirectory(String uri, String name) async {
    final normalizedUri = uri.trim();
    final normalizedName = name.trim().isEmpty ? 'Download' : name.trim();
    if (_downloadDirectoryUri == normalizedUri &&
        _downloadDirectoryName == normalizedName) {
      return;
    }
    _downloadDirectoryUri = normalizedUri;
    _downloadDirectoryName = normalizedName;
    notifyListeners();
    await _write(downloadDirectoryUriKey, _downloadDirectoryUri);
    await _write(downloadDirectoryNameKey, _downloadDirectoryName);
  }

  Future<void> clearDownloadDirectory() => setDownloadDirectory('', 'Download');

  /// Windows 下载完成后在资源管理器里定位文件（批量下载只弹一次）。
  Future<void> setOpenFolderAfterDownload(bool value) async {
    if (_openFolderAfterDownload == value) return;
    _openFolderAfterDownload = value;
    notifyListeners();
    await _write(openFolderAfterDownloadKey, value ? 'true' : 'false');
  }

  Future<void> setDriveOrder(List<String> order) async {
    final next = order
        .where((e) => e.trim().isNotEmpty)
        .toList(growable: false);
    if (_listEquals(_driveOrder, next)) return;
    _driveOrder = next;
    notifyListeners();
    await _write(driveOrderKey, next.join(','));
  }

  Future<void> setHideUnloggedDrives(bool value) async {
    if (_hideUnloggedDrives == value) return;
    _hideUnloggedDrives = value;
    notifyListeners();
    await _write(hideUnloggedDrivesKey, value ? 'true' : 'false');
  }

  /// 隐藏调试里的「忽略 SSL 证书」：立即更新全局 TLS 策略并落库。
  Future<void> setIgnoreSslCert(bool value) async {
    if (_ignoreSslCert == value) return;
    _ignoreSslCert = value;
    NetworkTls.allowBadCertificates = value;
    notifyListeners();
    await _write(ignoreSslCertKey, value ? 'true' : 'false');
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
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
