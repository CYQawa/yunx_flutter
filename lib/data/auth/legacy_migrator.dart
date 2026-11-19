/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqlite3/sqlite3.dart';

import '../db/app_database.dart';
import 'account_repository.dart';

/// 一条历史账号列到新凭证字段的映射。
class _FieldSpec {
  const _FieldSpec(this.column, this.purposeField);

  /// 老表里的列名
  final String column;

  /// 解密用途（`<平台>.<字段>`），与 Android 版 AAD 一致
  final String purposeField;
}

class _TableSpec {
  const _TableSpec({
    required this.table,
    required this.platform,
    required this.kind,
    required this.fields,
    this.platformColumn,
  });

  final String table;
  final String platform;
  final CredentialKind kind;
  final List<_FieldSpec> fields;

  /// video_account 这类按行带平台名的表
  final String? platformColumn;
}

const _legacySpecs = <_TableSpec>[
  _TableSpec(
    table: 'quark_account',
    platform: 'quark',
    kind: CredentialKind.cookie,
    fields: [_FieldSpec('cookie', 'quark.cookie')],
  ),
  _TableSpec(
    table: 'uc_account',
    platform: 'uc',
    kind: CredentialKind.cookie,
    fields: [_FieldSpec('cookie', 'uc.cookie')],
  ),
  _TableSpec(
    table: 'baidu_account',
    platform: 'baidu',
    kind: CredentialKind.cookie,
    fields: [_FieldSpec('cookie', 'baidu.cookie')],
  ),
  _TableSpec(
    table: 'c139_account',
    platform: 'c139',
    kind: CredentialKind.cookie,
    fields: [
      _FieldSpec('cookie', 'c139.cookie'),
      _FieldSpec('authorization', 'c139.authorization'),
    ],
  ),
  _TableSpec(
    table: 'pan115_account',
    platform: 'pan115',
    kind: CredentialKind.cookie,
    fields: [_FieldSpec('cookie', 'pan115.cookie')],
  ),
  _TableSpec(
    table: 'lanzou_account',
    platform: 'lanzou',
    kind: CredentialKind.cookie,
    fields: [_FieldSpec('cookie', 'lanzou.cookie')],
  ),
  _TableSpec(
    table: 'pan123_account',
    platform: 'pan123',
    kind: CredentialKind.token,
    fields: [
      _FieldSpec('accessToken', 'pan123.accessToken'),
      _FieldSpec('account', 'pan123.account'),
    ],
  ),
  _TableSpec(
    table: 'guangya_account',
    platform: 'guangya',
    kind: CredentialKind.token,
    fields: [
      _FieldSpec('accessToken', 'guangya.accessToken'),
      _FieldSpec('refreshToken', 'guangya.refreshToken'),
      _FieldSpec('deviceId', 'guangya.deviceId'),
      _FieldSpec('deviceSign', 'guangya.deviceSign'),
      _FieldSpec('account', 'guangya.account'),
    ],
  ),
  _TableSpec(
    table: 'ilanzou_account',
    platform: 'ilanzou',
    kind: CredentialKind.token,
    fields: [
      _FieldSpec('appToken', 'ilanzou.appToken'),
      _FieldSpec('password', 'ilanzou.password'),
      _FieldSpec('uuid', 'ilanzou.uuid'),
      _FieldSpec('account', 'ilanzou.account'),
      _FieldSpec('userId', 'ilanzou.userId'),
    ],
  ),
  _TableSpec(
    table: 'xunlei_account',
    platform: 'xunlei',
    kind: CredentialKind.token,
    fields: [
      _FieldSpec('accessToken', 'xunlei.accessToken'),
      _FieldSpec('refreshToken', 'xunlei.refreshToken'),
      _FieldSpec('deviceId', 'xunlei.deviceId'),
      _FieldSpec('captchaToken', 'xunlei.captchaToken'),
      // 网页登录的 token 只能配网页 OAuth 客户端刷新；漏掉这一列会让
      // 升级用户的网页账号被当成 App 账号续期，表现为「刚登录就过期」。
      _FieldSpec('authType', 'xunlei.authType'),
    ],
  ),
  _TableSpec(
    table: 'video_account',
    platform: 'video',
    kind: CredentialKind.cookie,
    platformColumn: 'platform',
    fields: [_FieldSpec('cookie', 'video.cookie')],
  ),
];

class LegacyMigrationResult {
  const LegacyMigrationResult({
    required this.imported,
    required this.invalid,
    required this.skipped,
  });

  final int imported;
  final int invalid;
  final int skipped;

  static const none = LegacyMigrationResult(imported: 0, invalid: 0, skipped: 0);

  @override
  String toString() =>
      '导入 $imported 个账号（$invalid 个凭证需重新登录，跳过 $skipped 行）';
}

/// 旧版（Android Kotlin）数据库迁移。
///
/// 只读打开 `databases/yunx.db`，把账号搬进新库，**不删改老文件**。
/// 老库里的 `yunx:v1:` 密文通过平台通道用旧 Keystore 密钥解开；
/// 解不开就保留原值并把账号标为失效，绝不丢数据。
class LegacyMigrator {
  LegacyMigrator(
    this._db,
    this._repo, {
    MethodChannel? channel,
    this.legacyFile,
  }) : _channel = channel ?? const MethodChannel('yunx/legacy_crypto');

  final AppDatabase _db;
  final AccountRepository _repo;
  final MethodChannel _channel;

  /// 测试注入；为空时按真实路径探测
  final File? legacyFile;

  static const _flagKey = 'legacy_imported';

  Future<bool> _alreadyImported() async {
    final row = await (_db.select(_db.metaEntries)
          ..where((t) => t.key.equals(_flagKey)))
        .getSingleOrNull();
    return row?.value == '1';
  }

  /// 执行迁移（幂等，失败不抛给调用方）
  Future<LegacyMigrationResult> runIfNeeded() async {
    final db = _db;

    try {
      if (await _alreadyImported()) return LegacyMigrationResult.none;

      final file = legacyFile ?? await AppDatabase.legacyDatabaseFile();
      if (file == null) {
        await _markImported(db);
        return LegacyMigrationResult.none;
      }

      final legacy = sqlite3.open(file.path, mode: OpenMode.readOnly);
      var imported = 0;
      var invalid = 0;
      var skipped = 0;
      try {
        final tables = legacy
            .select("SELECT name FROM sqlite_master WHERE type='table'")
            .map((row) => '${row['name']}')
            .toSet();

        for (final spec in _legacySpecs) {
          if (!tables.contains(spec.table)) continue;
          final rows = legacy.select('SELECT * FROM "${spec.table}"');
          for (final row in rows) {
            final ok = await _importRow(spec, row, invalidCredential: () => invalid++);
            if (ok) {
              imported++;
            } else {
              skipped++;
            }
          }
        }
      } finally {
        legacy.close();
      }

      await _markImported(db);
      return LegacyMigrationResult(
        imported: imported,
        invalid: invalid,
        skipped: skipped,
      );
    } catch (_) {
      // 迁移失败不能挡住启动；下次启动会重试
      return LegacyMigrationResult.none;
    }
  }

  Future<bool> _importRow(
    _TableSpec spec,
    Row row, {
    required void Function() invalidCredential,
  }) async {
    final rawId = row['id'];
    if (rawId == null) return false;

    final credential = <String, String>{};
    var needsRelogin = false;

    for (final field in spec.fields) {
      var value = '${row[field.column] ?? ''}';
      if (value.isEmpty) continue;
      if (value.startsWith('yunx:v1:')) {
        final decrypted = await _decrypt(field.purposeField, value);
        if (decrypted == null) {
          needsRelogin = true;
          value = value; // 保留密文，不丢数据
        } else {
          value = decrypted;
        }
      }
      credential[field.column] = value;
    }

    if (credential.isEmpty) return false;
    if (needsRelogin) invalidCredential();

    final rowPlatform = spec.platformColumn == null
        ? spec.platform
        : '${spec.platform}:${row[spec.platformColumn!] ?? ''}';

    await _repo.upsert(
      id: 'legacy:${spec.table}:$rawId',
      platform: rowPlatform,
      nickname: '${row['nickname'] ?? ''}',
      kind: spec.kind,
      credential: credential,
    );

    final remark = '${row['remark'] ?? ''}';
    if (remark.isNotEmpty) {
      await _repo.updateRemark('legacy:${spec.table}:$rawId', remark);
    }
    if ('${row['isPrimary'] ?? 0}' == '1') {
      await _repo.setPrimary(rowPlatform, 'legacy:${spec.table}:$rawId');
    }
    if (needsRelogin) {
      await _repo.markInvalid('legacy:${spec.table}:$rawId');
    }
    return true;
  }

  Future<String?> _decrypt(String purpose, String stored) async {
    try {
      return await _channel.invokeMethod<String>(
        'decrypt',
        {'purpose': purpose, 'value': stored},
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _markImported(AppDatabase db) async {
    await db.into(db.metaEntries).insertOnConflictUpdate(
          MetaEntriesCompanion.insert(key: _flagKey, value: '1'),
        );
  }
}
