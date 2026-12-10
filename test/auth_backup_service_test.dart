/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/backup/auth_backup_crypto.dart';
import 'package:yunx/data/backup/auth_backup_file_store.dart';
import 'package:yunx/data/backup/auth_backup_service.dart';
import 'package:yunx/data/db/app_database.dart';

class _FastCrypto extends AuthBackupCrypto {
  const _FastCrypto();

  @override
  Future<String> encrypt({
    required String password,
    required String plainText,
  }) async => 'encrypted';

  @override
  Future<String> decrypt({
    required String password,
    required String base64Text,
  }) async => '{}';
}

class _MemoryStore implements AuthBackupFileStore {
  String? savedContent;
  String? savedName;
  AuthBackupFile? picked;
  bool cancelSave = false;

  @override
  Future<String?> save({
    required String suggestedName,
    required String content,
  }) async {
    if (cancelSave) return null;
    savedName = suggestedName;
    savedContent = content;
    return 'custom.yunx';
  }

  @override
  Future<AuthBackupFile?> pick() async => picked;
}

void main() {
  test(
    '导出加密文件后可在另一数据库恢复',
    timeout: const Timeout(Duration(minutes: 2)),
    () async {
      final sourceDb = AppDatabase.memory();
      final targetDb = AppDatabase.memory();
      addTearDown(sourceDb.close);
      addTearDown(targetDb.close);
      final source = AccountRepository(sourceDb);
      await source.upsert(
        id: 'quark:1',
        platform: 'quark',
        nickname: '导出账号',
        kind: CredentialKind.cookie,
        credential: const {'cookie': '__pus=a; __puus=b'},
      );
      final store = _MemoryStore();
      final service = AuthBackupService(source, files: store);

      final name = await service.export(
        password: '12345678',
        loggedInOnly: true,
      );
      expect(name, 'custom.yunx');
      expect(store.savedContent, isNotNull);
      expect(AuthBackupCrypto.isEncrypted(store.savedContent!), isTrue);

      final target = AccountRepository(targetDb);
      final restored = await AuthBackupService(target)
          .restore(content: store.savedContent!, password: '12345678');
      expect(restored, 1);
      expect((await target.byPlatform('quark')).single.nickname, '导出账号');
    },
  );

  test('取消保存返回 null，不产生文件', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final store = _MemoryStore()..cancelSave = true;
    final service = AuthBackupService(
      AccountRepository(db),
      crypto: const _FastCrypto(),
      files: store,
    );
    expect(
      await service.export(password: '12345678', loggedInOnly: true),
      isNull,
    );
    expect(store.savedContent, isNull);
  });

  test('选择文件走注入的文件存储', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final store = _MemoryStore()
      ..picked = const AuthBackupFile(name: 'pick.yunx', content: 'content');
    final service = AuthBackupService(AccountRepository(db), files: store);
    final file = await service.pickFile();
    expect(file?.name, 'pick.yunx');
    expect(file?.content, 'content');
  });
}
