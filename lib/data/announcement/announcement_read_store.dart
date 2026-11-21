/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import '../db/app_database.dart';

/// 公告已读记录。服务端没有已读接口，只有本地记录。
///
/// 与 Kotlin 版同口径：按最新在前保存，最多保留 500 条；打开详情或关掉启动弹窗都算已读。
class AnnouncementReadStore {
  AnnouncementReadStore(this._db);

  static const String storageKey = 'announcement_read_ids';
  static const int maxKeep = 500;

  final AppDatabase _db;

  Future<Set<String>> load() async {
    try {
      final row = await (_db.select(
        _db.settings,
      )..where((t) => t.key.equals(storageKey))).getSingleOrNull();
      if (row == null || row.value.trim().isEmpty) return <String>{};
      final decoded = jsonDecode(row.value);
      if (decoded is! List) return <String>{};
      return {
        for (final item in decoded.take(maxKeep))
          if (item is String && item.trim().isNotEmpty) item.trim(),
      };
    } catch (_) {
      return <String>{};
    }
  }

  /// 返回 true 表示新增了一条已读。
  Future<bool> markRead(String id, Set<String> current) async {
    if (id.isEmpty || current.contains(id)) return false;
    current.add(id);
    await _persist([id, ...current.where((existing) => existing != id)]);
    return true;
  }

  Future<int> markAllRead(Iterable<String> ids, Set<String> current) async {
    final addedIds = <String>[];
    for (final id in ids) {
      if (id.isNotEmpty && current.add(id)) addedIds.add(id);
    }
    if (addedIds.isNotEmpty) {
      await _persist([
        ...addedIds.reversed,
        ...current.where((existing) => !addedIds.contains(existing)),
      ]);
    }
    return addedIds.length;
  }

  Future<void> _persist(List<String> ids) async {
    final ordered = ids.take(maxKeep).toList(growable: false);
    try {
      await _db
          .into(_db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(
              key: storageKey,
              value: jsonEncode(ordered),
            ),
          );
    } catch (_) {
      // 已读记录失败不影响公告内容，下次启动最多重复显示一次
    }
  }
}
