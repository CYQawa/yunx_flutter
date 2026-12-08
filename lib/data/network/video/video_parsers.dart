/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'acfun_parser.dart';
import 'bilibili_parser.dart';
import 'douyin_parser.dart';
import 'kuaishou_parser.dart';
import 'pixiv_parser.dart';
import 'video_http.dart';
import 'video_parser.dart';
import 'video_platform.dart';
import 'weibo_parser.dart';
import 'xhs_parser.dart';

/// 平台 → 解析器注册表。
class VideoParsers {
  factory VideoParsers({VideoHttp? http, List<VideoParser>? parsers}) {
    final resolvedHttp = http ?? VideoHttp();
    final list =
        parsers ??
        <VideoParser>[
          DouyinParser(http: resolvedHttp),
          KuaishouParser(http: resolvedHttp),
          WeiboParser(http: resolvedHttp),
          AcFunParser(http: resolvedHttp),
          BilibiliParser(http: resolvedHttp),
          XhsParser(http: resolvedHttp),
          PixivParser(http: resolvedHttp),
        ];
    return VideoParsers._(resolvedHttp, list);
  }

  VideoParsers._(this.http, this.all) {
    for (final parser in all) {
      _byPlatform[parser.platform] = parser;
    }
  }

  final VideoHttp http;
  final List<VideoParser> all;
  final Map<VideoPlatform, VideoParser> _byPlatform = {};

  VideoParser? of(VideoPlatform platform) => _byPlatform[platform];

  /// 账号页展示顺序：免登录平台在前、需要登录的聚在最后。
  List<VideoPlatform> get supportedPlatforms => [
    for (final platform in VideoPlatform.accountOrder)
      if (_byPlatform.containsKey(platform)) platform,
  ];
}
