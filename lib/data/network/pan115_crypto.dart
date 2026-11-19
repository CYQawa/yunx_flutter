/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// 115「电脑端」下载接口的 RSA/XOR 请求响应编解码。
abstract final class Pan115Crypto {
  static const List<int> _keyTable = [
    0xf0, 0xe5, 0x69, 0xae, 0xbf, 0xdc, 0xbf, 0x8a,
    0x1a, 0x45, 0xe8, 0xbe, 0x7d, 0xa6, 0x73, 0xb8,
    0xde, 0x8f, 0xe7, 0xc4, 0x45, 0xda, 0x86, 0xc4,
    0x9b, 0x64, 0x8b, 0x14, 0x6a, 0xb4, 0xf1, 0xaa,
    0x38, 0x01, 0x35, 0x9e, 0x26, 0x69, 0x2c, 0x86,
    0x00, 0x6b, 0x4f, 0xa5, 0x36, 0x34, 0x62, 0xa6,
    0x2a, 0x96, 0x68, 0x18, 0xf2, 0x4a, 0xfd, 0xbd,
    0x6b, 0x97, 0x8f, 0x4d, 0x8f, 0x89, 0x13, 0xb7,
    0x6c, 0x8e, 0x93, 0xed, 0x0e, 0x0d, 0x48, 0x3e,
    0xd7, 0x2f, 0x88, 0xd8, 0xfe, 0xfe, 0x7e, 0x86,
    0x50, 0x95, 0x4f, 0xd1, 0xeb, 0x83, 0x26, 0x34,
    0xdb, 0x66, 0x7b, 0x9c, 0x7e, 0x9d, 0x7a, 0x81,
    0x32, 0xea, 0xb6, 0x33, 0xde, 0x3a, 0xa9, 0x59,
    0x34, 0x66, 0x3b, 0xaa, 0xba, 0x81, 0x60, 0x48,
    0xb9, 0xd5, 0x81, 0x9c, 0xf8, 0x6c, 0x84, 0x77,
    0xff, 0x54, 0x78, 0x26, 0x5f, 0xbe, 0xe8, 0x1e,
    0x36, 0x9f, 0x34, 0x80, 0x5c, 0x45, 0x2c, 0x9b,
    0x76, 0xd5, 0x1b, 0x8f, 0xcc, 0xc3, 0xb8, 0xf5,
  ];

  static const List<int> _longKey = [
    0x78, 0x06, 0xad, 0x4c, 0x33, 0x86,
    0x5d, 0x18, 0x4c, 0x01, 0x3f, 0x46,
  ];

  static final BigInt _modulus = BigInt.parse(
    '8686980c0f5a24c4b9d43020cd2c22703ff3f450756529058b1cf88f09b86021'
    '36477198a6e2683149659bd122c33592fdb5ad47944ad1ea4d36c6b172aad633'
    '8c3bb6ac6227502d010993ac967d1aef00f0c8e038de2e4d3bc2ec368af2e9f1'
    '0a6f1eda4f7262f136420c07c331b871bf139f74f3010e3c4fe57df3afb71683',
    radix: 16,
  );
  static final BigInt _exponent = BigInt.from(0x10001);
  static final Random _random = Random.secure();

  static Uint8List newKey() =>
      Uint8List.fromList(List.generate(16, (_) => _random.nextInt(256)));

  static String encode(String payload, Uint8List key) {
    final body = Uint8List.fromList(utf8.encode(payload));
    _symmetricEncode(body, key);
    final plain = Uint8List(16 + body.length)
      ..setRange(0, 16, key)
      ..setRange(16, 16 + body.length, body);
    return base64.encode(_rsaEncrypt(plain));
  }

  static String decode(String data, Uint8List key) {
    final decrypted = _rsaDecrypt(base64.decode(data));
    if (decrypted.length <= 16) {
      throw const FormatException('115 下载响应长度异常');
    }
    final salt = decrypted.sublist(0, 16);
    final body = Uint8List.fromList(decrypted.sublist(16));
    _symmetricDecode(body, key, salt);
    return utf8.decode(body);
  }

  static void _symmetricEncode(Uint8List data, Uint8List key) {
    _xorTransform(data, _deriveKey(key, 4));
    _reverse(data);
    _xorTransform(data, Uint8List.fromList(_longKey));
  }

  static void _symmetricDecode(
    Uint8List data,
    Uint8List key,
    Uint8List salt,
  ) {
    _xorTransform(data, _deriveKey(salt, 12));
    _reverse(data);
    _xorTransform(data, _deriveKey(key, 4));
  }

  static Uint8List _deriveKey(Uint8List seed, int size) {
    final out = Uint8List(size);
    for (var i = 0; i < size; i++) {
      final left = _keyTable[size * i];
      final right = _keyTable[size * (size - 1 - i)];
      out[i] = (((seed[i % seed.length] & 0xff) + left) & 0xff) ^ right;
    }
    return out;
  }

  static void _xorTransform(Uint8List data, Uint8List key) {
    final offset = data.length % 4;
    for (var i = 0; i < offset; i++) {
      data[i] = data[i] ^ key[i % key.length];
    }
    for (var i = offset; i < data.length; i++) {
      data[i] = data[i] ^ key[(i - offset) % key.length];
    }
  }

  static void _reverse(Uint8List data) {
    for (var i = 0, j = data.length - 1; i < j; i++, j--) {
      final value = data[i];
      data[i] = data[j];
      data[j] = value;
    }
  }

  static Uint8List _rsaEncrypt(List<int> input) {
    final out = <int>[];
    var offset = 0;
    while (offset < input.length) {
      final size = min(117, input.length - offset);
      final block = Uint8List(128)..fillRange(0, 128, 0xff);
      block[0] = 0;
      block[1] = 2;
      final separator = 128 - size - 1;
      block[separator] = 0;
      block.setRange(separator + 1, separator + 1 + size, input.sublist(offset, offset + size));
      out.addAll(_toFixedLength(_toBigInt(block).modPow(_exponent, _modulus)));
      offset += size;
    }
    return Uint8List.fromList(out);
  }

  static Uint8List _rsaDecrypt(List<int> input) {
    final out = <int>[];
    var offset = 0;
    while (offset < input.length) {
      final size = min(128, input.length - offset);
      final block = input.sublist(offset, offset + size);
      final plain = _toFixedLength(_toBigInt(block).modPow(_exponent, _modulus));
      var start = -1;
      for (var i = 2; i < plain.length; i++) {
        if (plain[i] == 0) {
          start = i + 1;
          break;
        }
      }
      if (start < 0 || start >= plain.length) {
        throw const FormatException('115 下载响应缺少 RSA 分隔符');
      }
      out.addAll(plain.sublist(start));
      offset += size;
    }
    return Uint8List.fromList(out);
  }

  static BigInt _toBigInt(List<int> bytes) {
    var value = BigInt.zero;
    for (final byte in bytes) {
      value = (value << 8) | BigInt.from(byte & 0xff);
    }
    return value;
  }

  static Uint8List _toFixedLength(BigInt value) {
    var hex = value.toRadixString(16);
    if (hex.length % 2 == 1) hex = '0$hex';
    final raw = hex.isEmpty ? <int>[] : _hexBytes(hex);
    final out = Uint8List(128);
    if (raw.length > 128) {
      out.setRange(0, 128, raw.sublist(raw.length - 128));
    } else {
      out.setRange(128 - raw.length, 128, raw);
    }
    return out;
  }

  static List<int> _hexBytes(String hex) {
    final out = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      out.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return out;
  }
}
