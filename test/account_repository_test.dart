/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/auth/legacy_migrator.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/network/xunlei_web_credential.dart';

/// 造一份 Room 形态的旧库
File _createLegacyDb() {
  final dir = Directory.systemTemp.createTempSync('yunx_legacy');
  final file = File('${dir.path}/yunx.db');
  final db = sqlite3.open(file.path);
  db.execute('''
    CREATE TABLE quark_account (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      cookie TEXT NOT NULL,
      nickname TEXT NOT NULL,
      updatedAt INTEGER NOT NULL,
      isPrimary INTEGER NOT NULL,
      remark TEXT NOT NULL
    );
  ''');
  db.execute('''
    CREATE TABLE pan115_account (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      cookie TEXT NOT NULL,
      nickname TEXT NOT NULL,
      updatedAt INTEGER NOT NULL,
      isPrimary INTEGER NOT NULL,
      remark TEXT NOT NULL
    );
  ''');
  db.execute('''
    CREATE TABLE video_account (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      platform TEXT NOT NULL,
      cookie TEXT NOT NULL,
      nickname TEXT NOT NULL,
      updatedAt INTEGER NOT NULL,
      isPrimary INTEGER NOT NULL,
      remark TEXT NOT NULL
    );
  ''');

  db.execute(
    "INSERT INTO quark_account (cookie, nickname, updatedAt, isPrimary, remark) "
    "VALUES ('__pus=a; __puus=b', '老夸克', 1, 1, '主号')",
  );
  // 旧密文：迁移时解不开，应保留原文并标记失效
  db.execute(
    "INSERT INTO pan115_account (cookie, nickname, updatedAt, isPrimary, remark) "
    "VALUES ('yunx:v1:AAAA:BBBB', '老115', 2, 1, '')",
  );
  db.execute(
    "INSERT INTO video_account (platform, cookie, nickname, updatedAt, isPrimary, remark) "
    "VALUES ('bilibili', 'SESSDATA=x', '老B站', 3, 1, '')",
  );
  db.close();
  return file;
}

void main() {
  late AppDatabase db;
  late AccountRepository repo;

  setUp(() {
    db = AppDatabase.memory();
    repo = AccountRepository(db);
  });

  tearDown(() => db.close());

  test('新增账号自动成为主账号，第二个不抢主账号', () async {
    await repo.upsert(
      id: 'a1',
      platform: 'quark',
      nickname: '甲',
      kind: CredentialKind.cookie,
      credential: {'cookie': '__pus=1; __puus=2'},
    );
    await repo.upsert(
      id: 'a2',
      platform: 'quark',
      nickname: '乙',
      kind: CredentialKind.cookie,
      credential: {'cookie': '__pus=3; __puus=4'},
    );

    final accounts = await repo.byPlatform('quark');
    expect(accounts, hasLength(2));
    expect(accounts.where((a) => a.isPrimary), hasLength(1));
    expect(accounts.first.id, 'a1');
  });

  test('设主账号互斥，删除主账号后自动提升', () async {
    for (final id in ['a1', 'a2']) {
      await repo.upsert(
        id: id,
        platform: 'quark',
        nickname: id,
        kind: CredentialKind.cookie,
        credential: {'cookie': 'x'},
      );
    }
    await repo.setPrimary('quark', 'a2');

    var accounts = await repo.byPlatform('quark');
    expect(accounts.firstWhere((a) => a.isPrimary).id, 'a2');

    await repo.delete('a2');
    accounts = await repo.byPlatform('quark');
    expect(accounts, hasLength(1));
    expect(accounts.single.isPrimary, isTrue);
  });

  test('旧库迁移：明文账号、失效密文、视频平台前缀都正确', () async {
    final file = _createLegacyDb();
    addTearDown(() => file.parent.deleteSync(recursive: true));

    final migrator = LegacyMigrator(db, repo, legacyFile: file);
    final result = await migrator.runIfNeeded();

    expect(result.imported, 3);
    expect(result.invalid, 1);

    final quark = await repo.byPlatform('quark');
    expect(quark.single.nickname, '老夸克');
    expect(quark.single.remark, '主号');
    expect(quark.single.isPrimary, isTrue);

    final pan115 = await repo.byPlatform('pan115');
    expect(pan115.single.status, AccountStatus.invalid);
    // 解不开的密文原样保留，绝不丢数据
    expect(pan115.single.credential['cookie'], startsWith('yunx:v1:'));

    final bilibili = await repo.byPlatform('video:bilibili');
    expect(bilibili.single.nickname, '老B站');
  });

  test('迁移幂等：第二次不再重复导入', () async {
    final file = _createLegacyDb();
    addTearDown(() => file.parent.deleteSync(recursive: true));

    final migrator = LegacyMigrator(db, repo, legacyFile: file);
    await migrator.runIfNeeded();
    final second = await migrator.runIfNeeded();

    expect(second.imported, 0);
    expect(await repo.byPlatform('quark'), hasLength(1));
  });

  test('旧库迁移：迅雷网页登录的 authType 一并保留', () async {
    final dir = Directory.systemTemp.createTempSync('yunx_legacy_xunlei');
    final file = File('${dir.path}/yunx.db');
    final legacy = sqlite3.open(file.path);
    legacy.execute('''
      CREATE TABLE xunlei_account (
        id TEXT PRIMARY KEY NOT NULL,
        accessToken TEXT NOT NULL,
        refreshToken TEXT NOT NULL,
        deviceId TEXT NOT NULL,
        captchaToken TEXT NOT NULL,
        nickname TEXT NOT NULL,
        authType TEXT NOT NULL DEFAULT '',
        updatedAt INTEGER NOT NULL,
        isPrimary INTEGER NOT NULL,
        remark TEXT NOT NULL
      );
    ''');
    legacy.execute(
      "INSERT INTO xunlei_account "
      "(id, accessToken, refreshToken, deviceId, captchaToken, nickname, "
      "authType, updatedAt, isPrimary, remark) "
      "VALUES ('xunlei', 'at', 'rt', 'dev', 'cap', '老迅雷', "
      "'${XunleiWebCredential.authType}', 1, 1, '')",
    );
    legacy.close();
    addTearDown(() => dir.deleteSync(recursive: true));

    final migrator = LegacyMigrator(db, repo, legacyFile: file);
    await migrator.runIfNeeded();

    final accounts = await repo.byPlatform('xunlei');
    expect(accounts, hasLength(1));
    expect(
      accounts.single.credential['authType'],
      XunleiWebCredential.authType,
    );
    // 网页 token 的续期必须用网页 client_id，authType 不能丢
    expect(accounts.single.credential['refreshToken'], 'rt');
  });
}
