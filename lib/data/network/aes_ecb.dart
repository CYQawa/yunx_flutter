/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// AES-128 / ECB / PKCS5Padding（只做「加密后转十六进制」这一件事）。
///
/// 蓝奏云优享版把请求时间戳按 `AES/ECB/PKCS5Padding(key="lanZouY-disk-app")` 加密后
/// 作为 `timestamp` 查询参数（Android 版 `ILanzouApi.aesHex`）。Flutter 侧没有现成的
/// AES 依赖，而这块逻辑只有 16 字节块、无 IV、无填充分支，实现在这里比引入第三方包更可控。
class AesEcb {
  const AesEcb._();

  static const int blockSize = 16;

  /// 加密 [plain]（UTF-8）并返回小写十六进制串。
  static String encryptHex(String plain, String key) =>
      encryptBytesHex(_utf8(plain), _utf8(key));

  /// 按字节加密（单测用 NIST 向量核对；业务侧走 [encryptHex]）。
  static String encryptBytesHex(List<int> data, List<int> keyBytes) {
    if (keyBytes.length != 16) {
      throw ArgumentError.value(keyBytes, 'key', 'AES-128 需要 16 字节密钥');
    }
    final padded = _pkcs5Pad(data);
    final roundKeys = _expandKey(keyBytes);
    final out = <int>[];
    for (var offset = 0; offset < padded.length; offset += blockSize) {
      final block = padded.sublist(offset, offset + blockSize);
      out.addAll(_encryptBlock(block, roundKeys));
    }
    final buffer = StringBuffer();
    for (final byte in out) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  /// AES-128-CBC 加密，随机 IV 前置，输出 base64（139 分享请求体）。
  static String encryptCbcBase64(String plain, String key, {List<int>? iv}) {
    final keyBytes = _utf8(key);
    if (keyBytes.length != 16) {
      throw ArgumentError.value(keyBytes, 'key', 'AES-128 需要 16 字节密钥');
    }
    final effectiveIv = iv != null
        ? List<int>.from(iv)
        : List<int>.generate(16, (_) => _random.nextInt(256));
    if (effectiveIv.length != 16) {
      throw ArgumentError.value(effectiveIv, 'iv', 'AES-CBC 需要 16 字节 IV');
    }
    final padded = _pkcs5Pad(_utf8(plain));
    final roundKeys = _expandKey(keyBytes);
    final out = <int>[...effectiveIv];
    var previous = effectiveIv;
    for (var offset = 0; offset < padded.length; offset += blockSize) {
      final block = List<int>.generate(
        blockSize,
        (i) => padded[offset + i] ^ previous[i],
      );
      final encrypted = _encryptBlock(block, roundKeys);
      out.addAll(encrypted);
      previous = encrypted;
    }
    return base64.encode(out);
  }

  /// AES-128-CBC 解密：base64 → IV 前置密文 → PKCS5 去填充；若为 gzip 先解压。
  static String decryptCbcBase64(String encoded, String key) {
    final keyBytes = _utf8(key);
    if (keyBytes.length != 16) {
      throw ArgumentError.value(keyBytes, 'key', 'AES-128 需要 16 字节密钥');
    }
    final raw = base64.decode(encoded);
    if (raw.length < 32 || raw.length % 16 != 0) {
      throw const FormatException('AES-CBC 密文长度异常');
    }
    final iv = raw.sublist(0, 16);
    final roundKeys = _expandKey(keyBytes);
    final out = <int>[];
    var previous = iv;
    for (var offset = 16; offset < raw.length; offset += 16) {
      final block = raw.sublist(offset, offset + 16);
      final decrypted = _decryptBlock(block, roundKeys);
      out.addAll(
        List<int>.generate(16, (i) => decrypted[i] ^ previous[i]),
      );
      previous = block;
    }
    final pad = out.isEmpty ? 0 : out.last;
    if (pad <= 0 || pad > 16 || pad > out.length) {
      throw const FormatException('AES-CBC 填充异常');
    }
    final body = out.sublist(0, out.length - pad);
    final bytes = Uint8List.fromList(body);
    if (bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
      return utf8.decode(gzip.decode(bytes));
    }
    return utf8.decode(bytes);
  }

  static final List<int> _invSbox = () {
    final out = List<int>.filled(256, 0);
    for (var i = 0; i < 256; i++) {
      out[_sbox[i]] = i;
    }
    return out;
  }();

  static List<int> _decryptBlock(List<int> block, List<int> roundKeys) {
    final state = List<int>.from(block);
    _addRoundKey(state, roundKeys, 10);
    for (var round = 9; round >= 1; round--) {
      _invShiftRows(state);
      _invSubBytes(state);
      _addRoundKey(state, roundKeys, round);
      _invMixColumns(state);
    }
    _invShiftRows(state);
    _invSubBytes(state);
    _addRoundKey(state, roundKeys, 0);
    return state;
  }

  static void _invSubBytes(List<int> state) {
    for (var i = 0; i < 16; i++) {
      state[i] = _invSbox[state[i]];
    }
  }

  static void _invShiftRows(List<int> state) {
    for (var row = 1; row < 4; row++) {
      final values = [
        state[row],
        state[row + 4],
        state[row + 8],
        state[row + 12],
      ];
      for (var col = 0; col < 4; col++) {
        state[row + 4 * ((col + row) % 4)] = values[col];
      }
    }
  }

  static void _invMixColumns(List<int> state) {
    for (var col = 0; col < 4; col++) {
      final i = col * 4;
      final a0 = state[i];
      final a1 = state[i + 1];
      final a2 = state[i + 2];
      final a3 = state[i + 3];
      state[i] = _gmul(a0, 14) ^ _gmul(a1, 11) ^ _gmul(a2, 13) ^ _gmul(a3, 9);
      state[i + 1] = _gmul(a0, 9) ^ _gmul(a1, 14) ^ _gmul(a2, 11) ^ _gmul(a3, 13);
      state[i + 2] = _gmul(a0, 13) ^ _gmul(a1, 9) ^ _gmul(a2, 14) ^ _gmul(a3, 11);
      state[i + 3] = _gmul(a0, 11) ^ _gmul(a1, 13) ^ _gmul(a2, 9) ^ _gmul(a3, 14);
    }
  }

  static int _gmul(int a, int b) {
    var x = a & 0xff;
    var y = b & 0xff;
    var result = 0;
    while (y > 0) {
      if (y & 1 != 0) result ^= x;
      x = _xtime(x);
      y >>= 1;
    }
    return result & 0xff;
  }

  static final Random _random = Random.secure();

  static List<int> _utf8(String text) {
    final bytes = <int>[];
    for (final rune in text.runes) {
      if (rune < 0x80) {
        bytes.add(rune);
      } else if (rune < 0x800) {
        bytes.add(0xc0 | (rune >> 6));
        bytes.add(0x80 | (rune & 0x3f));
      } else if (rune < 0x10000) {
        bytes.add(0xe0 | (rune >> 12));
        bytes.add(0x80 | ((rune >> 6) & 0x3f));
        bytes.add(0x80 | (rune & 0x3f));
      } else {
        bytes.add(0xf0 | (rune >> 18));
        bytes.add(0x80 | ((rune >> 12) & 0x3f));
        bytes.add(0x80 | ((rune >> 6) & 0x3f));
        bytes.add(0x80 | (rune & 0x3f));
      }
    }
    return bytes;
  }

  /// PKCS#5/PKCS#7：整块时补满一整块（16 字节）—— 与 Java 的 PKCS5Padding 一致
  static List<int> _pkcs5Pad(List<int> data) {
    final pad = blockSize - data.length % blockSize;
    return [...data, ...List<int>.filled(pad, pad)];
  }

  /// 密钥扩展：16 字节 → 11 轮 × 16 字节
  static List<int> _expandKey(List<int> key) {
    final w = List<int>.filled(176, 0);
    w.setRange(0, 16, key);
    var offset = 16;
    var rcon = 0x01;
    while (offset < 176) {
      var t0 = w[offset - 4];
      var t1 = w[offset - 3];
      var t2 = w[offset - 2];
      var t3 = w[offset - 1];
      if (offset % 16 == 0) {
        final first = t0;
        t0 = _sbox[t1] ^ rcon;
        t1 = _sbox[t2];
        t2 = _sbox[t3];
        t3 = _sbox[first];
        rcon = _xtime(rcon);
      }
      w[offset] = w[offset - 16] ^ t0;
      w[offset + 1] = w[offset - 15] ^ t1;
      w[offset + 2] = w[offset - 14] ^ t2;
      w[offset + 3] = w[offset - 13] ^ t3;
      offset += 4;
    }
    return w;
  }

  static List<int> _encryptBlock(List<int> block, List<int> roundKeys) {
    final state = List<int>.from(block);
    _addRoundKey(state, roundKeys, 0);
    for (var round = 1; round <= 9; round++) {
      _subBytes(state);
      _shiftRows(state);
      _mixColumns(state);
      _addRoundKey(state, roundKeys, round);
    }
    _subBytes(state);
    _shiftRows(state);
    _addRoundKey(state, roundKeys, 10);
    return state;
  }

  static void _addRoundKey(List<int> state, List<int> roundKeys, int round) {
    final base = round * 16;
    for (var i = 0; i < 16; i++) {
      state[i] ^= roundKeys[base + i];
    }
  }

  static void _subBytes(List<int> state) {
    for (var i = 0; i < 16; i++) {
      state[i] = _sbox[state[i]];
    }
  }

  /// 行移位：状态按列存储，`state[row + 4 * col]`
  static void _shiftRows(List<int> state) {
    for (var row = 1; row < 4; row++) {
      final values = [
        state[row],
        state[row + 4],
        state[row + 8],
        state[row + 12],
      ];
      for (var col = 0; col < 4; col++) {
        state[row + 4 * col] = values[(col + row) % 4];
      }
    }
  }

  static void _mixColumns(List<int> state) {
    for (var col = 0; col < 4; col++) {
      final i = col * 4;
      final a0 = state[i];
      final a1 = state[i + 1];
      final a2 = state[i + 2];
      final a3 = state[i + 3];
      state[i] = _xtime(a0) ^ (_xtime(a1) ^ a1) ^ a2 ^ a3;
      state[i + 1] = a0 ^ _xtime(a1) ^ (_xtime(a2) ^ a2) ^ a3;
      state[i + 2] = a0 ^ a1 ^ _xtime(a2) ^ (_xtime(a3) ^ a3);
      state[i + 3] = (_xtime(a0) ^ a0) ^ a1 ^ a2 ^ _xtime(a3);
    }
  }

  static int _xtime(int value) {
    final shifted = (value << 1) & 0xff;
    return (value & 0x80) != 0 ? shifted ^ 0x1b : shifted;
  }

  static const List<int> _sbox = [
    0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, //
    0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
    0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0,
    0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
    0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc,
    0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
    0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a,
    0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
    0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0,
    0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
    0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b,
    0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
    0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85,
    0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
    0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5,
    0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
    0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17,
    0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
    0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88,
    0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
    0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c,
    0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
    0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9,
    0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
    0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6,
    0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
    0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e,
    0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
    0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94,
    0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
    0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68,
    0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16,
  ];
}
