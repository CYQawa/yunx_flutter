/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'auth_backup_exception.dart';

/// 跨平台认证备份加解密。
///
/// 格式与 Kotlin 版 `AuthBackupCrypto` 完全一致：
/// `Base64(ASCII magic + salt(16) + iv(12) + AES-GCM ciphertext + tag(16))`。
/// V2 使用 210000 次 PBKDF2-HMAC-SHA256，V1 保留 10000 次以兼容旧文件。
class AuthBackupCrypto {
  const AuthBackupCrypto();

  static const magicV2 = 'YUNX_AUTH_V2';
  static const magicV1 = 'YUNX_AUTH_V1';
  static const iterationsV2 = 210000;
  static const iterationsV1 = 10000;
  static const saltLength = 16;
  static const ivLength = 12;
  static const keyBits = 256;
  static const tagLength = 16;

  static final _magicV2Bytes = ascii.encode(magicV2);
  static final _magicV1Bytes = ascii.encode(magicV1);

  Future<String> encrypt({
    required String password,
    required String plainText,
  }) async {
    final result = await Isolate.run(
      () => _encryptWorker({'password': password, 'plainText': plainText}),
    );
    final error = result['error'];
    if (error != null) throw AuthBackupException(error);
    return result['value'] ?? '';
  }

  Future<String> decrypt({
    required String password,
    required String base64Text,
  }) async {
    final result = await Isolate.run(
      () => _decryptWorker({'password': password, 'base64Text': base64Text}),
    );
    final error = result['error'];
    if (error != null) throw AuthBackupException(error);
    return result['value'] ?? '';
  }

  Future<String> _encryptDirect({
    required String password,
    required String plainText,
  }) async {
    final salt = _randomBytes(saltLength);
    final iv = _randomBytes(ivLength);
    final key = await _deriveKey(password, salt, iterationsV2);
    final algorithm = AesGcm.with256bits();
    final box = await algorithm.encrypt(
      utf8.encode(plainText),
      secretKey: key,
      nonce: iv,
    );
    final output = <int>[
      ..._magicV2Bytes,
      ...salt,
      ...iv,
      ...box.cipherText,
      ...box.mac.bytes,
    ];
    return base64Encode(output);
  }

  Future<String> _decryptDirect({
    required String password,
    required String base64Text,
  }) async {
    final List<int> raw;
    try {
      raw = base64Decode(base64Text.trim());
    } catch (_) {
      throw const AuthBackupException('认证备份文件已损坏');
    }

    final (magic, iterations) = _matchMagic(raw);
    final offset = magic.length;
    final minimum = offset + saltLength + ivLength + tagLength;
    if (raw.length < minimum) {
      throw const AuthBackupException('认证备份文件已损坏');
    }
    final salt = raw.sublist(offset, offset + saltLength);
    final iv = raw.sublist(offset + saltLength, offset + saltLength + ivLength);
    final cipherText = raw.sublist(
      offset + saltLength + ivLength,
      raw.length - tagLength,
    );
    final mac = raw.sublist(raw.length - tagLength);
    try {
      final key = await _deriveKey(password, salt, iterations);
      final algorithm = AesGcm.with256bits();
      final clearText = await algorithm.decrypt(
        SecretBox(cipherText, nonce: iv, mac: Mac(mac)),
        secretKey: key,
      );
      return utf8.decode(clearText);
    } on SecretBoxAuthenticationError {
      throw const AuthBackupException('密码错误，解密失败');
    } catch (_) {
      throw const AuthBackupException('密码错误，解密失败');
    }
  }

  static bool isEncrypted(String content) {
    final text = content.trim();
    if (text.isEmpty) return false;
    try {
      final raw = base64Decode(text);
      return _startsWith(raw, _magicV2Bytes) || _startsWith(raw, _magicV1Bytes);
    } catch (_) {
      return false;
    }
  }

  static (List<int>, int) _matchMagic(List<int> raw) {
    if (_startsWith(raw, _magicV2Bytes)) {
      return (_magicV2Bytes, iterationsV2);
    }
    if (_startsWith(raw, _magicV1Bytes)) {
      return (_magicV1Bytes, iterationsV1);
    }
    throw const AuthBackupException('不是有效的 YunX 认证备份文件');
  }

  static Future<SecretKey> _deriveKey(
    String password,
    List<int> salt,
    int iterations,
  ) {
    final pbkdf2 = Pbkdf2.hmacSha256(iterations: iterations, bits: keyBits);
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
  }

  static List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  static bool _startsWith(List<int> value, List<int> prefix) {
    if (value.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (value[i] != prefix[i]) return false;
    }
    return true;
  }
}

Future<Map<String, String>> _encryptWorker(Map<String, String> args) async {
  try {
    final value = await const AuthBackupCrypto()._encryptDirect(
      password: args['password'] ?? '',
      plainText: args['plainText'] ?? '',
    );
    return {'value': value};
  } on AuthBackupException catch (error) {
    return {'error': error.message};
  } catch (_) {
    return {'error': '导出失败'};
  }
}

Future<Map<String, String>> _decryptWorker(Map<String, String> args) async {
  try {
    final value = await const AuthBackupCrypto()._decryptDirect(
      password: args['password'] ?? '',
      base64Text: args['base64Text'] ?? '',
    );
    return {'value': value};
  } on AuthBackupException catch (error) {
    return {'error': error.message};
  } catch (_) {
    return {'error': '密码错误，解密失败'};
  }
}
