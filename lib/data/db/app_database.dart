/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

/// 账号表。
///
/// 凭证与 Android 版保持一致，明文存 JSON（应用私有目录）：
/// cookie 型为 `{"cookie": "..."}`，token 型为各自的 token 字段。
@DataClassName('AccountRow')
class Accounts extends Table {
  TextColumn get id => text()();
  TextColumn get platform => text()();
  TextColumn get nickname => text().withDefault(const Constant(''))();
  TextColumn get remark => text().withDefault(const Constant(''))();
  BoolColumn get isPrimary => boolean().withDefault(const Constant(false))();

  /// cookie | token
  TextColumn get credentialKind => text()();

  /// 凭证 JSON
  TextColumn get credential => text()();

  /// active | invalid（凭证失效需重新登录）
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// 设置项键值对。
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// 内部元信息（迁移标记等）。
class MetaEntries extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Accounts, Settings, MetaEntries])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  AppDatabase.open() : super(_openConnection());

  /// 内存库，测试用
  AppDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  static QueryExecutor _openConnection() {
    return LazyDatabase(() async {
      final dir = await getApplicationSupportDirectory();
      final file = File(p.join(dir.path, 'yunx_flutter.db'));
      return NativeDatabase.createInBackground(file);
    });
  }

  /// 旧版 Room 数据库路径（`<app>/databases/yunx.db`）
  static Future<File?> legacyDatabaseFile() async {
    try {
      final support = await getApplicationSupportDirectory();
      final file = File(p.join(support.parent.path, 'databases', 'yunx.db'));
      return await file.exists() ? file : null;
    } catch (_) {
      return null;
    }
  }
}
