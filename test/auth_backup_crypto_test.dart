/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/backup/auth_backup_crypto.dart';
import 'package:yunx/data/backup/auth_backup_exception.dart';

void main() {
  const plain = '{"app":"yunx_auth_backup"}';
  const password = '12345678';

  // 由 Python cryptography（PBKDF2-HMAC-SHA256 + AES-256-GCM）独立生成，
  // salt = 0..15，iv = 0..11，用来校验 Dart 实现与 Kotlin 旧格式一致。
  const v2Vector =
      'WVVOWF9BVVRIX1YyAAECAwQFBgcICQoLDA0ODwABAgMEBQYHCAkKC3ECMyYo5gWjNP9O'
      'IyBrK8fqYW5BlTu8CzSsYhoWfo1Wuyz5mDPz5CRMbA==';
  const v1Vector =
      'WVVOWF9BVVRIX1YxAAECAwQFBgcICQoLDA0ODwABAgMEBQYHCAkKC/orxDBy/2lgAXcE'
      'jcq3Obilg/jJvpRvMO2ds4MnJVKSi5d4CzlwaZ5s2Q==';

  test('V2 固定向量可解密，格式与 Kotlin 旧实现兼容', () async {
    final text = await const AuthBackupCrypto().decrypt(
      password: password,
      base64Text: v2Vector,
    );
    expect(text, plain);
  });

  test('V1 固定向量仍可解密', () async {
    final text = await const AuthBackupCrypto().decrypt(
      password: password,
      base64Text: v1Vector,
    );
    expect(text, plain);
  });

  test('加密后可解密并带正确 magic', () async {
    const crypto = AuthBackupCrypto();
    final encrypted = await crypto.encrypt(
      password: password,
      plainText: plain,
    );
    expect(AuthBackupCrypto.isEncrypted(encrypted), isTrue);
    expect(
      await crypto.decrypt(password: password, base64Text: encrypted),
      plain,
    );
  });

  test('错误密码、损坏密文和非法 magic 都给出明确异常', () async {
    const crypto = AuthBackupCrypto();
    expect(
      () => crypto.decrypt(password: '87654321', base64Text: v2Vector),
      throwsA(
        isA<AuthBackupException>().having(
          (e) => e.message,
          'message',
          '密码错误，解密失败',
        ),
      ),
    );

    final raw = base64Decode(v2Vector);
    raw[raw.length - 1] ^= 0x01;
    expect(
      () => crypto.decrypt(password: password, base64Text: base64Encode(raw)),
      throwsA(isA<AuthBackupException>()),
    );

    expect(
      () => crypto.decrypt(
        password: password,
        base64Text: base64Encode(utf8.encode('not a backup')),
      ),
      throwsA(isA<AuthBackupException>()),
    );
    expect(AuthBackupCrypto.isEncrypted('not base64 !!!'), isFalse);
  });
}
