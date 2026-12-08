/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'video_http.dart';
import 'video_json.dart';
import 'video_link_parser.dart';
import 'video_models.dart';
import 'video_naming.dart';
import 'video_parser.dart';
import 'video_platform.dart';
import 'video_webview.dart';

/// 哔哩哔哩：`x/web-interface/view` + `x/player/playurl` 单文件 durl。
///
/// Flutter 下载链路目前没有 Kotlin 原版的 `DashMuxer`，所以登录后也固定走原版的
/// `fnval=1&platform=html5` 单文件回退路径：牺牲一部分清晰度，换取「下完就能播放」。
/// DASH 分轨解析与本地合轨留到后续接入原生 mux 时再开。
class BilibiliParser extends VideoParser {
  BilibiliParser({required this.http});

  final VideoHttp http;

  static const _viewUrl = 'https://api.bilibili.com/x/web-interface/view';
  static const _playUrl = 'https://api.bilibili.com/x/player/playurl';
  static const _navUrl = 'https://api.bilibili.com/x/web-interface/nav';

  @override
  VideoPlatform get platform => VideoPlatform.bilibili;

  Map<String, String> _apiHeaders(String cookie) => {
    'User-Agent': VideoHttp.uaChrome,
    'Referer': 'https://www.bilibili.com/',
    if (cookie.isNotEmpty) 'Cookie': cookie,
  };

  Map<String, String> _mediaHeaders(String cookie) => _apiHeaders(cookie);

  @override
  Future<String?> validateCookie(String cookie) async {
    if (cookie.trim().isEmpty) return null;
    try {
      final json = await http.getJson(
        _navUrl,
        headers: _apiHeaders(cookie),
        what: '校验哔哩哔哩登录态',
      );
      final data = jsonFieldMap(json, 'data');
      if (data == null || !jsonBool(data['isLogin'])) return null;
      return jsonField(data, 'uname');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<VideoParseResult> parse(
    DetectedVideoLink link,
    String cookie, {
    VideoWebViewRunner? webView,
  }) async {
    final isBvid = link.id.toLowerCase().startsWith('bv');
    final viewUrl = isBvid
        ? '$_viewUrl?bvid=${link.id}'
        : '$_viewUrl?aid=${link.id.replaceFirst(RegExp('^av'), '')}';
    final view = await http.getJson(
      viewUrl,
      headers: _apiHeaders(cookie),
      what: '获取哔哩哔哩视频信息',
    );
    final code = jsonFieldInt(view, 'code');
    if (code != 0) {
      throw VideoParseException(
        VideoParseErrorKind.notFound,
        '哔哩哔哩接口返回错误 $code：${jsonField(view, 'message')}',
      );
    }
    final data = jsonFieldMap(view, 'data');
    if (data == null) {
      throw const VideoParseException(
        VideoParseErrorKind.unknown,
        '哔哩哔哩没有返回视频数据',
      );
    }

    final bvid = jsonField(data, 'bvid');
    final pages = jsonFieldList(data, 'pages');
    final firstPage = pages == null || pages.isEmpty
        ? null
        : jsonMap(pages.first);
    var cid = firstPage == null ? 0 : jsonFieldInt(firstPage, 'cid');
    if (cid <= 0) cid = jsonFieldInt(data, 'cid');
    if (bvid.isEmpty || cid <= 0) {
      throw const VideoParseException(
        VideoParseErrorKind.unknown,
        '哔哩哔哩没有返回 bvid 或 cid',
      );
    }

    final title = jsonField(data, 'title');
    final fileBase = videoFileBase(title, 'bilibili_$bvid');
    final play = await http.getJson(
      '$_playUrl?bvid=$bvid&cid=$cid&qn=80&fnval=1&fnver=0&fourk=1'
      '&platform=html5&high_quality=1',
      headers: _apiHeaders(cookie),
      what: '获取哔哩哔哩播放地址',
    );
    final playData = jsonFieldMap(play, 'data');
    final durl = jsonFieldList(playData, 'durl');
    if (durl == null || durl.isEmpty) {
      throw VideoParseException(
        VideoParseErrorKind.unsupported,
        '哔哩哔哩没有返回可下载的视频流'
        '（code=${jsonFieldInt(play, 'code')}）',
      );
    }
    final first = jsonMap(durl.first);
    final url = secureUrl(jsonField(first, 'url'));
    if (url.isEmpty) {
      throw const VideoParseException(
        VideoParseErrorKind.blocked,
        '哔哩哔哩返回了空的视频直链，请稍后重试',
      );
    }
    final size = jsonFieldInt(first, 'size', fallback: -1);
    final quality = _qualityLabel(jsonFieldInt(playData, 'quality'));

    final owner = jsonFieldMap(data, 'owner');
    final mid = owner == null ? 0 : jsonFieldInt(owner, 'mid');
    return VideoParseResult(
      platform: platform,
      title: title,
      author: owner == null ? '' : jsonField(owner, 'name'),
      authorId: mid > 0 ? '$mid' : '',
      avatar: owner == null ? '' : secureUrl(jsonField(owner, 'face')),
      cover: secureUrl(jsonField(data, 'pic')),
      text: jsonField(data, 'desc'),
      timestampSeconds: jsonFieldInt(data, 'pubdate'),
      url: 'https://www.bilibili.com/video/$bvid',
      medias: [
        VideoMedia(
          url: url,
          kind: VideoMediaKind.video,
          fileName: '$fileBase.mp4',
          size: size > 0 ? size : -1,
          headers: _mediaHeaders(cookie),
          quality: quality,
        ),
      ],
    );
  }

  String _qualityLabel(int qn) {
    return switch (qn) {
      6 || 7 => '240P',
      16 => '360P',
      32 => '480P',
      64 => '720P',
      74 => '720P60',
      80 => '1080P',
      112 => '1080P+',
      116 => '1080P60',
      120 => '4K',
      _ => qn > 0 ? '画质 $qn' : '',
    };
  }
}
