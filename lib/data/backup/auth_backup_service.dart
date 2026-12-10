/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:flutter/services.dart';

import '../auth/account_repository.dart';
import 'auth_backup_crypto.dart';
import 'auth_backup_exception.dart';
import 'auth_backup_file_store.dart';

export 'auth_backup_exception.dart';

/// 认证备份的 Dart 侧：负责 Kotlin 兼容 JSON、跨平台加解密与文件选择。
class AuthBackupService {
  AuthBackupService(
    this.repository, {
    MethodChannel? channel,
    AuthBackupCrypto? crypto,
    AuthBackupFileStore? files,
  }) : _crypto = crypto ?? const AuthBackupCrypto(),
       _files = files ?? defaultAuthBackupFileStore(channel: channel);

  static const appTag = 'yunx_auth_backup';
  static const schemaVersion = 1;

  final AccountRepository repository;
  final AuthBackupCrypto _crypto;
  final AuthBackupFileStore _files;

  static const _driveFields = <String, List<String>>{
    'quark': ['cookie'],
    'uc': ['cookie'],
    'baidu': ['cookie'],
    'pan115': ['cookie'],
    'lanzou': ['cookie'],
    'c139': ['cookie', 'authorization'],
    'xunlei': [
      'accessToken',
      'refreshToken',
      'deviceId',
      'captchaToken',
      'authType',
    ],
    'pan123': ['accessToken', 'account'],
    'guangya': [
      'accessToken',
      'refreshToken',
      'deviceId',
      'deviceSign',
      'account',
    ],
    'ilanzou': ['appToken', 'uuid', 'account', 'password', 'userId'],
  };

  static const _videoFields = ['cookie'];

  Future<String> buildJson({required bool loggedInOnly}) async {
    final all = await repository.all();
    final accounts = <Map<String, dynamic>>[];
    for (final account in all) {
      final isVideo = account.platform.startsWith('video:');
      final fields = isVideo ? _videoFields : _driveFields[account.platform];
      if (fields == null) continue;
      if (loggedInOnly && !_hasPrimary(account, fields)) continue;
      // 网盘和视频平台都按账号逐条导出：id / 备注 / 主账号是区分同一平台
      // 多个账号的关键，缺一不可。
      accounts.add({
        'platform': account.platform,
        'id': account.id,
        ..._pick(account, fields),
        'nickname': account.nickname,
        'isPrimary': account.isPrimary,
        'remark': account.remark,
        'updatedAt': account.updatedAt.millisecondsSinceEpoch,
      });
    }
    return const JsonEncoder.withIndent('  ').convert({
      'app': appTag,
      'version': schemaVersion,
      'exportedAt': DateTime.now().millisecondsSinceEpoch,
      'accounts': accounts,
    });
  }

  /// 返回保存后的文件名；用户在桌面保存对话框中取消时返回 null。
  Future<String?> export({
    required String password,
    required bool loggedInOnly,
  }) async {
    if (password.length < 8) {
      throw const AuthBackupException('密码至少需要 8 位');
    }
    final json = await buildJson(loggedInOnly: loggedInOnly);
    final encrypted = await _crypto.encrypt(
      password: password,
      plainText: json,
    );
    if (encrypted.isEmpty) {
      throw const AuthBackupException('导出失败');
    }
    final stamp = DateTime.now();
    final name =
        'yunx_auth_backup_'
        '${stamp.year.toString().padLeft(4, '0')}'
        '${stamp.month.toString().padLeft(2, '0')}'
        '${stamp.day.toString().padLeft(2, '0')}_'
        '${stamp.hour.toString().padLeft(2, '0')}'
        '${stamp.minute.toString().padLeft(2, '0')}'
        '${stamp.second.toString().padLeft(2, '0')}.yunx';
    return _files.save(suggestedName: name, content: encrypted);
  }

  Future<AuthBackupFile?> pickFile() => _files.pick();

  static bool isEncrypted(String content) =>
      AuthBackupCrypto.isEncrypted(content);

  Future<int> restore({required String content, String? password}) async {
    var text = content.trim();
    if (text.isEmpty) throw const AuthBackupException('备份文件为空');
    if (isEncrypted(text)) {
      if (password == null || password.isEmpty) {
        throw const AuthBackupException('该备份已加密');
      }
      text = await _crypto.decrypt(password: password, base64Text: text);
      if (text.isEmpty) {
        throw const AuthBackupException('密码错误，解密失败');
      }
    }
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const AuthBackupException('备份文件格式无效');
    }
    if (decoded is! Map || decoded['app'] != appTag) {
      throw const AuthBackupException('不是云析认证备份文件');
    }
    final list = decoded['accounts'];
    if (list is! List) throw const AuthBackupException('备份中没有账号数据');

    // 先收集文件里所有显式 id。旧备份没有 id 时下面会生成回退 id，
    // 生成时必须避开这些显式 id，否则会覆盖文件里后面的真实账号。
    final reservedIds = <String>{};
    for (final raw in list) {
      if (raw is! Map) continue;
      final id = '${raw['id'] ?? ''}'.trim();
      if (id.isNotEmpty) reservedIds.add(id);
    }
    final usedIds = <String>{};

    var imported = 0;
    for (final raw in list) {
      if (raw is! Map) continue;
      final item = raw.map((k, v) => MapEntry('$k', v));
      final platform = '${item['platform'] ?? ''}';
      if (platform.isEmpty) continue;
      final isVideo = platform.startsWith('video:');
      final fields = isVideo ? _videoFields : _driveFields[platform];
      if (fields == null) continue;
      final credential = <String, String>{};
      for (final key in fields) {
        final value = '${item[key] ?? ''}';
        if (value.isNotEmpty) credential[key] = value;
      }
      if (credential.isEmpty) continue;
      final isToken = isVideo
          ? false
          : credential.containsKey('accessToken') ||
                credential.containsKey('appToken');
      final rawId = '${item['id'] ?? ''}'.trim();
      final String id;
      if (rawId.isNotEmpty && !usedIds.contains(rawId)) {
        usedIds.add(rawId);
        id = rawId;
      } else {
        id = _fallbackAccountId(platform, reservedIds, usedIds);
      }
      final updatedAt = item['updatedAt'];
      await repository.upsert(
        id: id,
        platform: platform,
        nickname: '${item['nickname'] ?? ''}',
        kind: isToken ? CredentialKind.token : CredentialKind.cookie,
        credential: credential,
        updatedAt: updatedAt is num ? updatedAt.toInt() : null,
      );
      final remark = '${item['remark'] ?? ''}';
      if (remark.isNotEmpty) await repository.updateRemark(id, remark);
      if (item['isPrimary'] == true) {
        await repository.setPrimary(platform, id);
      }
      imported++;
    }
    if (imported == 0) throw const AuthBackupException('没有可恢复的认证信息');
    return imported;
  }

  /// 旧备份没有账号 id，或同一文件里 id 重复时，按平台生成稳定且唯一的
  /// 回退 id：第一条沿用平台名，冲突时追加序号。这样旧版单账号备份仍能
  /// 覆盖原来的 `<platform>` 行，同一平台多账号也不会互相覆盖。
  static String _fallbackAccountId(
    String platform,
    Set<String> reservedIds,
    Set<String> usedIds,
  ) {
    var candidate = platform;
    var suffix = 0;
    while (reservedIds.contains(candidate) || usedIds.contains(candidate)) {
      suffix++;
      candidate = '$platform:$suffix';
    }
    usedIds.add(candidate);
    return candidate;
  }

  static bool _hasPrimary(Account account, List<String> fields) {
    if (fields.isEmpty) return false;
    return (account.credential[fields.first] ?? '').isNotEmpty;
  }

  static Map<String, String> _pick(Account account, List<String> fields) {
    return {
      for (final field in fields)
        if ((account.credential[field] ?? '').isNotEmpty)
          field: account.credential[field]!,
    };
  }
}
