/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:math';

import '../db/app_database.dart';

/// 123 云盘设备标识：同一设备长期不变，不参与签名。
///
/// 原版存 SharedPreferences；这里沿用项目内其他设备指纹的做法，存 meta 表。
class Pan123DeviceId {
  Pan123DeviceId._();

  static const String _key = 'pan123.login_uuid';
  static final Random _random = Random();

  static String? _value;

  /// 在创建任何 [Pan123Api] 之前调用；失败时保留随机兜底值。
  static Future<void> install(AppDatabase database) async {
    try {
      final row = await (database.select(
        database.metaEntries,
      )..where((t) => t.key.equals(_key))).getSingleOrNull();
      final saved = row?.value.trim() ?? '';
      if (saved.length == 32) {
        _value = saved;
        return;
      }
      final generated = _generate();
      await database
          .into(database.metaEntries)
          .insertOnConflictUpdate(
            MetaEntriesCompanion.insert(key: _key, value: generated),
          );
      _value = generated;
    } catch (_) {
      _value ??= _generate();
    }
  }

  static String get value => _value ??= _generate();

  static String _generate() =>
      List.generate(32, (_) => '0123456789abcdef'[_random.nextInt(16)]).join();
}
