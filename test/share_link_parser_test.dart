/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/network/lanzou_constants.dart';
import 'package:yunx/data/network/share_link_parser.dart';
import 'package:yunx/data/network/share_platform.dart';

void main() {
  test('各平台链接都能识别出 shareId', () {
    final cases = <String, (SharePlatform, String)>{
      'https://pan.quark.cn/s/Abc123?pwd=a1B2': (SharePlatform.quark, 'Abc123'),
      'https://drive.uc.cn/s/Abc123': (SharePlatform.uc, 'Abc123'),
      'https://pan.xunlei.com/s/Abc_123-xy': (SharePlatform.xunlei, 'Abc_123-xy'),
      'https://pan.baidu.com/s/1Abc_123-xy?pwd=9xYz': (SharePlatform.baidu, 'Abc_123-xy'),
      'https://yun.139.com/shareweb/#/w/i/Abc_123': (SharePlatform.c139, 'Abc_123'),
      'https://www.123pan.com/s/2785Vv-T4Ded': (SharePlatform.pan123, '2785Vv-T4Ded'),
      'https://115.com/s/swz54f736y2?password=y118': (SharePlatform.pan115, 'swz54f736y2'),
      'https://www.guangyapan.com/s/Share123': (SharePlatform.guangya, 'Share123'),
    };

    cases.forEach((text, expected) {
      final parsed = ShareLinkParser.parse(text);
      expect(parsed, isNotNull, reason: '未能解析: $text');
      expect(parsed!.platform, expected.$1, reason: text);
      expect(parsed.shareId, expected.$2, reason: text);
    });
  });

  test('文案里的提取码能取到', () {
    final parsed = ShareLinkParser.parse('链接 https://drive.uc.cn/s/Abc123 提取码：a1B2');
    expect(parsed?.pwd, 'a1B2');
  });

  test('115 的两种形态', () {
    final withQuery = ShareLinkParser.parse('https://115cdn.com/s/swz54f736y2?password=y118');
    expect(withQuery?.platform, SharePlatform.pan115);
    expect(withQuery?.shareId, 'swz54f736y2');
    expect(withQuery?.pwd, 'y118');

    final command = ShareLinkParser.parse('https://115.com/swz54f736y2-y118/');
    expect(command?.platform, SharePlatform.pan115);
    expect(command?.shareId, 'swz54f736y2');
    expect(command?.pwd, 'y118');
  });

  test('无关链接返回 null', () {
    expect(ShareLinkParser.parse('https://example.com/s/Abc123'), isNull);
    expect(ShareLinkParser.parse('这里没有链接'), isNull);
  });

  test('蓝奏云与优享版不会互相误判', () {
    final sub = ShareLinkParser.parse('https://wwx.lanzoui.com/iAbc123');
    expect(sub?.platform, SharePlatform.lanzou);
    expect(sub?.shareId, 'iAbc123');

    final folder = ShareLinkParser.parse('https://pan.lanzou.com/bFolder1?pwd=a1B2');
    expect(folder?.platform, SharePlatform.lanzou);
    expect(folder?.shareId, 'bFolder1');
    expect(folder?.pwd, 'a1B2');

    final ilanzou = ShareLinkParser.parse('https://www.ilanzou.com/s/Abc123');
    expect(ilanzou?.platform, SharePlatform.ilanzou);
    expect(ilanzou?.shareId, 'Abc123');

    final bare = ShareLinkParser.parse('https://ilanzou.com/s/Abc123');
    expect(bare?.platform, SharePlatform.ilanzou);
  });

  test('lanzn 新域名族', () {
    final file = ShareLinkParser.parse('https://wow2333.lanzn.com/iXnuF4c8sqmb');
    expect(file?.platform, SharePlatform.lanzou);
    expect(file?.shareId, 'iXnuF4c8sqmb');

    final folder = ShareLinkParser.parse('https://aaa.lanzn.com/b0abcd?pwd=1234');
    expect(folder?.platform, SharePlatform.lanzou);
    expect(folder?.shareId, 'b0abcd');
    expect(folder?.pwd, '1234');

    // 域名族必须与解析器保持一致，否则出现「抠得出 shareId、却判不是蓝奏」
    expect(LanzouConstants.isLanzouHost('wow2333.lanzn.com'), isTrue);
    expect(LanzouConstants.isLanzouHost('lanzn.com'), isTrue);
    expect(LanzouConstants.isLanzouHost('wwx.lanzoui.com'), isTrue);
    expect(LanzouConstants.isLanzouHost('www.ilanzou.com'), isFalse);
  });

  test('链接末尾带标点也能解析', () {
    final parsed = ShareLinkParser.parse('看看这个 https://pan.quark.cn/s/Abc123。');
    expect(parsed?.platform, SharePlatform.quark);
    expect(parsed?.shareId, 'Abc123');
  });
}
