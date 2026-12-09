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

/// 网盘链接收藏。
@DataClassName('BookmarkRow')
class Bookmarks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get link => text()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get platform => text().withDefault(const Constant(''))();
  TextColumn get pwd => text().withDefault(const Constant(''))();
  TextColumn get category => text().withDefault(const Constant('未分类'))();
  BoolColumn get homePinned => boolean().withDefault(const Constant(false))();
  TextColumn get homeLabel => text().withDefault(const Constant(''))();
  IntColumn get createTime => integer()();
}

/// 解析历史。
///
/// 只保存成功解析后的展示快照，原始链接仍指向平台；同一作品 / 分享按
/// `identity` 去重更新，避免重复解析把列表撑满。
@DataClassName('ParseHistoryRow')
class ParseHistoryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get identity => text()();

  /// video | share
  TextColumn get kind => text()();
  TextColumn get platformId => text().withDefault(const Constant(''))();
  TextColumn get platformName => text().withDefault(const Constant(''))();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get link => text()();
  TextColumn get pwd => text().withDefault(const Constant(''))();
  TextColumn get author => text().withDefault(const Constant(''))();
  TextColumn get cover => text().withDefault(const Constant(''))();
  TextColumn get detail => text().withDefault(const Constant(''))();
  IntColumn get createTime => integer()();
}

/// 内部元信息（迁移标记等）。
class MetaEntries extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// 下载任务。
@DataClassName('DownloadTaskRow')
class DownloadTasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get url => text()();
  TextColumn get finalUrl => text().withDefault(const Constant(''))();
  TextColumn get fileName => text()();
  TextColumn get mimeType => text().withDefault(const Constant(''))();
  TextColumn get workDir => text().withDefault(const Constant(''))();
  TextColumn get saveUri => text().withDefault(const Constant(''))();
  IntColumn get totalSize => integer().withDefault(const Constant(0))();
  IntColumn get downloadedSize => integer().withDefault(const Constant(0))();
  IntColumn get status => integer().withDefault(const Constant(0))();
  TextColumn get error => text().withDefault(const Constant(''))();
  TextColumn get headersJson => text().withDefault(const Constant('{}'))();
  TextColumn get platform => text().withDefault(const Constant(''))();
  TextColumn get accountId => text().nullable()();
  TextColumn get cleanupDirFid => text().nullable()();
  IntColumn get chunkCount => integer().withDefault(const Constant(0))();
  IntColumn get createTime => integer()();
  IntColumn get completedAt => integer().withDefault(const Constant(0))();
  IntColumn get avgSpeed => integer().withDefault(const Constant(0))();
  TextColumn get etag => text().withDefault(const Constant(''))();
  TextColumn get lastModified => text().withDefault(const Constant(''))();
  TextColumn get engine => text().withDefault(const Constant('builtin'))();
  TextColumn get engineTaskId => text().withDefault(const Constant(''))();
}

@DriftDatabase(
  tables: [
    Accounts,
    Settings,
    MetaEntries,
    Bookmarks,
    DownloadTasks,
    ParseHistoryEntries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  AppDatabase.open() : super(_openConnection());

  /// 内存库，测试用
  AppDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(bookmarks);
      }
      if (from < 3) {
        await m.createTable(downloadTasks);
      }
      if (from < 4) {
        await m.createTable(parseHistoryEntries);
      }
    },
  );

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
