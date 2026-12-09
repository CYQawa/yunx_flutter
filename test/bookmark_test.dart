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
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:yunx/data/auth/bookmark_repository.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/features/bookmarks/bookmarks_page.dart';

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

    await repo.update(
      id,
      link: 'https://pan.quark.cn/s/edited',
      title: '编辑后的标题',
      platform: '夸克网盘',
      pwd: '',
      category: '其他',
      homeLabel: '编辑后的快捷方式',
    );
    all = await repo.all();
    expect(all.single.link, 'https://pan.quark.cn/s/edited');
    expect(all.single.title, '编辑后的标题');
    expect(all.single.platform, '夸克网盘');
    expect(all.single.pwd, isEmpty);
    expect(all.single.category, '其他');
    expect(all.single.homeLabel, '编辑后的快捷方式');
    expect(all.single.homePinned, isTrue);

    await repo.delete(id);
    expect(await repo.all(), isEmpty);
  });

  test('空标题回退显示链接，分类空值回退未分类', () async {
    await repo.insert(link: 'https://example.com/s/1', category: '');
    final item = (await repo.all()).single;
    expect(item.displayTitle, 'https://example.com/s/1');
    expect(item.category, '未分类');
  });

  testWidgets('收藏页可编辑标题、链接、分类与快捷方式名称', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final id = await repo.insert(
      link: 'https://pan.quark.cn/s/original',
      title: '原标题',
      platform: 'quark',
      pwd: 'a1B2',
      category: '未分类',
    );
    await tester.pumpWidget(MaterialApp(home: BookmarksPage(repository: repo)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('原标题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑收藏'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '新标题');
    await tester.enterText(
      find.byType(TextField).at(1),
      'https://pan.quark.cn/s/edited',
    );
    await tester.enterText(find.byType(TextField).at(2), '夸克网盘');
    await tester.enterText(find.byType(TextField).at(3), '');
    await tester.tap(find.text('未分类').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('文档').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final item = await repo.all();
    expect(item.single.id, id);
    expect(item.single.title, '新标题');
    expect(item.single.link, 'https://pan.quark.cn/s/edited');
    expect(item.single.platform, '夸克网盘');
    expect(item.single.pwd, isEmpty);
    expect(item.single.category, '文档');
    expect(item.single.homeLabel, isEmpty);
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
    final historyRows = await upgraded
        .select(upgraded.parseHistoryEntries)
        .get();
    expect(historyRows, isEmpty);
  });
}
