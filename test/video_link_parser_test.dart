/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/network/video/video_link_parser.dart';
import 'package:yunx/data/network/video/video_platform.dart';

void main() {
  test('识别七个视频平台的链接与短链', () {
    final cases = <String, (VideoPlatform, String, String)>{
      'https://v.douyin.com/abc123/': (VideoPlatform.douyin, 'short', ''),
      'https://www.douyin.com/video/7412345678901234567': (
        VideoPlatform.douyin,
        'video',
        '7412345678901234567',
      ),
      'https://www.douyin.com/user/self?modal_id=7412345678901234567': (
        VideoPlatform.douyin,
        'video',
        '7412345678901234567',
      ),
      'https://www.xiaohongshu.com/explore/65a1b2c3d4e5f67890123456': (
        VideoPlatform.xhs,
        'note',
        '65a1b2c3d4e5f67890123456',
      ),
      'https://v.kuaishou.com/AbCdEf': (VideoPlatform.kuaishou, 'short', ''),
      'https://www.kuaishou.com/short-video/3xabc': (
        VideoPlatform.kuaishou,
        'photo',
        '3xabc',
      ),
      'https://m.weibo.cn/status/P5kWdcfDe': (
        VideoPlatform.weibo,
        'status',
        'P5kWdcfDe',
      ),
      'https://video.weibo.com/show?fid=1034:5145615399845897': (
        VideoPlatform.weibo,
        'fid',
        '1034:5145615399845897',
      ),
      'https://www.acfun.cn/v/ac44332211': (
        VideoPlatform.acfun,
        'ac',
        '44332211',
      ),
      'https://b23.tv/AbCd12': (VideoPlatform.bilibili, 'short', ''),
      'https://www.bilibili.com/video/BV1xx411c7mD': (
        VideoPlatform.bilibili,
        'video',
        'BV1xx411c7mD',
      ),
      'https://www.pixiv.net/artworks/12345678': (
        VideoPlatform.pixiv,
        'artwork',
        '12345678',
      ),
    };
    for (final entry in cases.entries) {
      final parsed = VideoLinkParser.parse(entry.key);
      expect(parsed, isNotNull, reason: entry.key);
      expect(parsed!.platform, entry.value.$1, reason: entry.key);
      expect(parsed.kind, entry.value.$2, reason: entry.key);
      expect(parsed.id, entry.value.$3, reason: entry.key);
    }
  });

  test('从整段分享文案取链接并去掉尾标点', () {
    final parsed = VideoLinkParser.parse(
      '7.89 复制打开抖音，看看【作者的作品】 https://v.douyin.com/iRNBho6G/，'
      '这个视频真好看',
    );
    expect(parsed, isNotNull);
    expect(parsed!.platform, VideoPlatform.douyin);
    expect(parsed.url, isNot(endsWith('，')));
    expect(parsed.isShortLink, isTrue);
  });

  test('不把网盘链接和裸数字当成视频链接', () {
    expect(VideoLinkParser.parse('https://pan.quark.cn/s/abc123'), isNull);
    expect(VideoLinkParser.parse('7412345678901234567'), isNull);
    expect(VideoLinkParser.parse('没有链接'), isNull);
  });

  test('小红书短链保留查询串，后续解析需要 xsec_token', () {
    final parsed = VideoLinkParser.parse(
      'http://xhslink.com/a/AbCd?xsec_token=XYZ&xsec_source=pc_share',
    );
    expect(parsed, isNotNull);
    expect(parsed!.platform, VideoPlatform.xhs);
    expect(parsed.isShortLink, isTrue);
    expect(parsed.url, contains('xsec_token=XYZ'));
    final normal = VideoLinkParser.parse(
      'https://www.xiaohongshu.com/explore/65a1b2c3d4e5f67890123456'
      '?xsec_token=XYZ&xsec_source=pc_share',
    );
    expect(normal, isNotNull);
    expect(normal!.url, contains('xsec_token=XYZ'));
  });
}
