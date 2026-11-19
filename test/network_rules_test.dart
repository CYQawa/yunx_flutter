/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */


import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/network/aes_ecb.dart';
import 'package:yunx/data/network/cookie_text.dart';
import 'package:yunx/data/network/xunlei_api.dart';
import 'package:yunx/data/network/xunlei_device_store.dart';

List<int> _hex(String text) {
  final bytes = <int>[];
  for (var i = 0; i + 2 <= text.length; i += 2) {
    bytes.add(int.parse(text.substring(i, i + 2), radix: 16));
  }
  return bytes;
}

void main() {
  group('AES-128/ECB（蓝奏优享 timestamp）', () {
    test('NIST 已知向量：单块与 Java PKCS5Padding 一致', () {
      // FIPS-197 附录 C.1：key 000102…0f，plaintext 00112233…ff → 69c4e0d8…
      final cipher = AesEcb.encryptBytesHex(
        _hex('00112233445566778899aabbccddeeff'),
        _hex('000102030405060708090a0b0c0d0e0f'),
      );
      // 16 字节明文整块时 PKCS5 会补满一整块，所以结果是两块
      expect(cipher.length, 64);
      expect(cipher.substring(0, 32), '69c4e0d86a7b0430d8cdb78070b4c55a');
    });

    test('13 位毫秒时间戳 → 32 位十六进制（与 Java 输出等长）', () {
      final cipher = AesEcb.encryptHex('1760000000000', 'lanZouY-disk-app');
      expect(cipher.length, 32);
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(cipher), isTrue);
    });

    test('密钥长度不对时直接报错，不静默产出错数据', () {
      expect(
        () => AesEcb.encryptHex('x', 'short-key'),
        throwsArgumentError,
      );
    });
  });

  group('粘贴 Cookie 整理', () {
    test('带 Cookie: 前缀的整行请求头', () {
      expect(
        normalizePastedCookie('Cookie: a=b; c=d'),
        'a=b; c=d',
      );
    });

    test('纯 k=v 原样保留', () {
      expect(normalizePastedCookie(' a=b; c=d '), 'a=b; c=d');
    });

    test('JSON 对象转成 k=v', () {
      expect(
        normalizePastedCookie('{"a":"b","c":"d"}'),
        'a=b; c=d',
      );
    });

    test('JSON 数组（EditThisCookie 导出）转成 k=v', () {
      expect(
        normalizePastedCookie(
          '[{"name":"a","value":"b"},{"name":"c","value":"d"}]',
        ),
        'a=b; c=d',
      );
    });

    test('null / 嵌套对象跳过，不写进 Cookie 头', () {
      expect(
        normalizePastedCookie('{"a":"b","z":null,"o":{"deep":1}}'),
        'a=b',
      );
    });

    test('不是合法 JSON 时原样返回', () {
      expect(normalizePastedCookie('{not json}'), '{not json}');
      expect(normalizePastedCookie('__pus=1; __puus=2'), '__pus=1; __puus=2');
    });
  });

  group('迅雷设备指纹', () {
    test('devicesign 公式与官方抓包指纹一致', () {
      // XunleiConstants.DEVICE_SIGN 就是「id + md5(sha1(id+package+appid+key))」的结果
      expect(
        XunleiDeviceStore.deviceSignFor(
          '78a70629a2b17d0b4302317ffa94807a',
        ),
        'div101.78a70629a2b17d0b4302317ffa94807a'
        '31491e163e795b39e798ed33ae58858b',
      );
    });

    test('不同设备生成的 devicesign 不同', () {
      final a = XunleiDeviceStore.deviceSignFor('a' * 32);
      final b = XunleiDeviceStore.deviceSignFor('b' * 32);
      expect(a, isNot(b));
      expect(a, startsWith('div101.${'a' * 32}'));
    });
  });

  group('迅雷登录请求', () {
    test('解析 reviewurl 的 creditkey / token', () {
      final map = XunleiApi.parseReviewUrl(
        'https://xunlei.com/verify?creditkey=abc&token=t%3D1&flag',
      );
      expect(map['creditkey'], 'abc');
      expect(map['token'], 't=1');
      expect(map.containsKey('flag'), isTrue);
      expect(map['flag'], '');
    });

    test('captcha_sign 是 "1." + 32 位十六进制，且同样输入稳定', () {
      final sign = XunleiApi.buildCaptchaSign('abc', '1760000000000');
      expect(RegExp(r'^1\.[0-9a-f]{32}$').hasMatch(sign), isTrue);
      expect(
        XunleiApi.buildCaptchaSign('abc', '1760000000000'),
        sign,
      );
      expect(
        XunleiApi.buildCaptchaSign('abc', '1760000000001'),
        isNot(sign),
      );
    });
  });

  test('AES-128-CBC 已知向量并可解密', () {
    final iv = _hex('000102030405060708090a0b0c0d0e0f');
    final cipher = AesEcb.encryptCbcBase64(
      'hello world',
      '0123456789abcdef',
      iv: iv,
    );
    // openssl enc -aes-128-cbc -K 30313233343536373839616263646566 -iv 000102...
    expect(cipher, 'AAECAwQFBgcICQoLDA0ODzkGmL6+/HeXqIDR99k4c6s=');
    expect(
      AesEcb.decryptCbcBase64(cipher, '0123456789abcdef'),
      'hello world',
    );
  });
}
