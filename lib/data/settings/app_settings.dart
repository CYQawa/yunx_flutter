/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';

/// 全局设置（对应 Android 版 SettingsRepository + ThemeController）。
///
/// 列表缩略图与 Kotlin 版使用同一个键 `cloud_thumbnails`、同样默认开启；
/// 读取完成或切换后通知界面，列表行据此决定是否发取图请求。
class AppSettings extends ChangeNotifier {
  AppSettings(this._db);

  static const cloudThumbnailsKey = 'cloud_thumbnails';

  final AppDatabase _db;

  bool _cloudThumbnails = true;
  bool _loaded = false;

  bool get cloudThumbnails => _cloudThumbnails;
  bool get loaded => _loaded;

  Future<void> load() async {
    try {
      final row = await (_db.select(
        _db.settings,
      )..where((t) => t.key.equals(cloudThumbnailsKey))).getSingleOrNull();
      if (row != null) {
        _cloudThumbnails = row.value != 'false';
      }
    } catch (_) {
      // 设置读失败时保持默认值，不阻断启动
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setCloudThumbnails(bool value) async {
    if (_cloudThumbnails == value) return;
    _cloudThumbnails = value;
    notifyListeners();
    try {
      await _db
          .into(_db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(
              key: cloudThumbnailsKey,
              value: value ? 'true' : 'false',
            ),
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
