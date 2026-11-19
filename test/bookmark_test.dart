/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:yunx/data/auth/bookmark_repository.dart';
import 'package:yunx/data/db/app_database.dart';

void main() {
  late AppDatabase db;
  late BookmarkRepository repo;

  setUp(() {
    db = AppDatabase.memory();
    repo = BookmarkRepository(db);
  });

  tearDown(() => db.close());

  test('收藏：新增、分类/主页标记、删除', () async {
    final id = await repo.insert(
      link: 'https://pan.quark.cn/s/abc',
      title: '测试分享',
      platform: 'quark',
      pwd: 'a1B2',
      category: '视频',
    );
    var all = await repo.all();
    expect(all.single.title, '测试分享');
    expect(all.single.category, '视频');
    expect(all.single.homePinned, isFalse);

    await repo.setCategory(id, '文档');
    await repo.setHomePinned(id, true);
    all = await repo.all();
    expect(all.single.category, '文档');
    expect(all.single.homePinned, isTrue);
    expect((await repo.homePinned()).single.id, id);

    await repo.delete(id);
    expect(await repo.all(), isEmpty);
  });

  test('空标题回退显示链接，分类空值回退未分类', () async {
    await repo.insert(link: 'https://example.com/s/1', category: '');
    final item = (await repo.all()).single;
    expect(item.displayTitle, 'https://example.com/s/1');
    expect(item.category, '未分类');
  });

  test('旧库 v1 升级到 v2 会自动创建 bookmarks 表', () async {
    final dir = Directory.systemTemp.createTempSync('yunx_db_upgrade');
    final file = File('${dir.path}/yunx.db');
    final legacy = sqlite3.open(file.path);
    legacy.execute('''
      CREATE TABLE accounts (
        id TEXT NOT NULL PRIMARY KEY,
        platform TEXT NOT NULL,
        nickname TEXT NOT NULL DEFAULT '',
        remark TEXT NOT NULL DEFAULT '',
        is_primary INTEGER NOT NULL DEFAULT 0,
        credential_kind TEXT NOT NULL,
        credential TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'active',
        updated_at INTEGER NOT NULL
      );
      CREATE TABLE settings (key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL);
      CREATE TABLE meta_entries (key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL);
      PRAGMA user_version = 1;
    ''');
    legacy.close();
    addTearDown(() => dir.deleteSync(recursive: true));

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final rows = await upgraded.select(upgraded.bookmarks).get();
    expect(rows, isEmpty);
  });
}
