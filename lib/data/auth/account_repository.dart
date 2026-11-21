/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';

/// 凭证类型。
enum CredentialKind { cookie, token }

/// 账号状态。
enum AccountStatus { active, invalid }

/// 账号（对外模型，凭证已解析成 Map）。
class Account {
  const Account({
    required this.id,
    required this.platform,
    required this.nickname,
    required this.remark,
    required this.isPrimary,
    required this.kind,
    required this.credential,
    required this.status,
    required this.updatedAt,
  });

  final String id;
  final String platform;
  final String nickname;
  final String remark;
  final bool isPrimary;
  final CredentialKind kind;
  final Map<String, String> credential;
  final AccountStatus status;
  final DateTime updatedAt;

  String get displayName =>
      remark.isNotEmpty ? remark : (nickname.isNotEmpty ? nickname : '已登录');

  String? get cookie => credential['cookie'];

  Account copyWith({String? nickname, String? remark, bool? isPrimary}) {
    return Account(
      id: id,
      platform: platform,
      nickname: nickname ?? this.nickname,
      remark: remark ?? this.remark,
      isPrimary: isPrimary ?? this.isPrimary,
      kind: kind,
      credential: credential,
      status: status,
      updatedAt: updatedAt,
    );
  }
}

class AccountRepository {
  AccountRepository(this._db);

  final AppDatabase _db;

  /// 迁移器等内部组件需要直接读 meta / 事务
  AppDatabase get database => _db;

  static Map<String, String> _decodeCredential(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry('$k', '$v'));
      }
    } on FormatException {
      // 老数据损坏时按空凭证处理，账号仍保留
    }
    return const <String, String>{};
  }

  static Account _toModel(AccountRow row) {
    final credential = _decodeCredential(row.credential);
    return Account(
      id: row.id,
      platform: row.platform,
      nickname: row.nickname,
      remark: row.remark,
      isPrimary: row.isPrimary,
      kind: row.credentialKind == 'token'
          ? CredentialKind.token
          : CredentialKind.cookie,
      credential: credential,
      status: row.status == 'invalid'
          ? AccountStatus.invalid
          : AccountStatus.active,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
    );
  }

  /// 全部账号，按平台 + 主账号优先排序
  Stream<List<Account>> watchAll() {
    final query = _db.select(_db.accounts)
      ..orderBy([
        (t) => OrderingTerm(expression: t.platform),
        (t) => OrderingTerm(expression: t.isPrimary, mode: OrderingMode.desc),
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return query.watch().map((rows) => rows.map(_toModel).toList());
  }

  /// 一次性取全部账号（页面刷新用，不建立长连接）
  Future<List<Account>> all() async {
    final rows = await (_db.select(_db.accounts)
          ..orderBy([
            (t) => OrderingTerm(expression: t.platform),
            (t) => OrderingTerm(expression: t.isPrimary, mode: OrderingMode.desc),
          ]))
        .get();
    return rows.map(_toModel).toList();
  }

  Future<List<Account>> byPlatform(String platform) async {
    final rows = await (_db.select(_db.accounts)
          ..where((t) => t.platform.equals(platform))
          ..orderBy([(t) => OrderingTerm(expression: t.isPrimary, mode: OrderingMode.desc)]))
        .get();
    return rows.map(_toModel).toList();
  }

  /// 按 id 取单条账号（令牌续期后回读用）
  Future<Account?> byId(String id) async {
    final row = await (_db.select(_db.accounts)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toModel(row);
  }

  /// 只更新凭证 JSON，保留昵称 / 备注 / 主账号 / 登录时间 / 状态。
  ///
  /// 迅雷 refresh_token 续期只换 access_token + refresh_token（对应原版
  /// `XunleiAccountRepository.updateTokens` 的 `copy(...)`），登录时间不能跟着变。
  Future<Account?> updateCredential(
    String id,
    Map<String, String> Function(Map<String, String> credential) transform,
  ) async {
    return _db.transaction(() async {
      final row = await (_db.select(_db.accounts)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (row == null) return null;
      final next = jsonEncode(transform(_decodeCredential(row.credential)));
      await (_db.update(_db.accounts)..where((t) => t.id.equals(id)))
          .write(AccountsCompanion(credential: Value(next)));
      return _toModel(row.copyWith(credential: next));
    });
  }

  Future<int> countByPlatform(String platform) async {
    final count = _db.accounts.id.count();
    final query = _db.selectOnly(_db.accounts)
      ..addColumns([count])
      ..where(_db.accounts.platform.equals(platform));
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  /// 新增或更新账号；该平台第一条自动设为主账号
  Future<void> upsert({
    required String id,
    required String platform,
    required String nickname,
    required CredentialKind kind,
    required Map<String, String> credential,
    int? updatedAt,
  }) async {
    await _db.transaction(() async {
      final existing = await (_db.select(_db.accounts)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();

      final isFirst = existing == null && await countByPlatform(platform) == 0;

      await _db.into(_db.accounts).insertOnConflictUpdate(
            AccountsCompanion.insert(
              id: id,
              platform: platform,
              nickname: Value(nickname),
              remark: Value(existing?.remark ?? ''),
              isPrimary: Value(isFirst || (existing?.isPrimary ?? false)),
              credentialKind: kind.name,
              credential: jsonEncode(credential),
              status: const Value('active'),
              updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
            ),
          );
    });
  }

  /// 设为主账号（同平台互斥）
  Future<void> setPrimary(String platform, String id) async {
    await _db.transaction(() async {
      await (_db.update(_db.accounts)
            ..where((t) => t.platform.equals(platform)))
          .write(const AccountsCompanion(isPrimary: Value(false)));
      await (_db.update(_db.accounts)..where((t) => t.id.equals(id)))
          .write(const AccountsCompanion(isPrimary: Value(true)));
    });
  }

  Future<void> updateRemark(String id, String remark) async {
    await (_db.update(_db.accounts)..where((t) => t.id.equals(id)))
        .write(AccountsCompanion(remark: Value(remark)));
  }

  Future<void> markInvalid(String id) async {
    await (_db.update(_db.accounts)..where((t) => t.id.equals(id)))
        .write(const AccountsCompanion(status: Value('invalid')));
  }

  /// 删除账号；删掉的若是主账号，把同平台最近一条提为主账号
  Future<void> delete(String id) async {
    await _db.transaction(() async {
      final target = await (_db.select(_db.accounts)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (target == null) return;

      await (_db.delete(_db.accounts)..where((t) => t.id.equals(id))).go();

      if (target.isPrimary) {
        final rest = await byPlatform(target.platform);
        if (rest.isNotEmpty) {
          await (_db.update(_db.accounts)
                ..where((t) => t.id.equals(rest.first.id)))
              .write(const AccountsCompanion(isPrimary: Value(true)));
        }
      }
    });
  }
}
