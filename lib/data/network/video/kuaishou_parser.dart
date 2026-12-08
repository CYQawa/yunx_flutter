/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'video_http.dart';
import 'video_json.dart';
import 'video_link_parser.dart';
import 'video_models.dart';
import 'video_naming.dart';
import 'video_parser.dart';
import 'video_platform.dart';
import 'video_webview.dart';

/// 快手：作品页 SSR 里的 `window.INIT_STATE`。
///
/// 必须使用 iPhone UA + `v.kuaishou.com` Referer；桌面 UA 会拿到不含 INIT_STATE 的桌面 SPA。
class KuaishouParser extends VideoParser {
  KuaishouParser({required this.http});

  final VideoHttp http;

  static const _referer = 'https://v.kuaishou.com/';

  @override
  VideoPlatform get platform => VideoPlatform.kuaishou;

  @override
  Future<VideoParseResult> parse(
    DetectedVideoLink link,
    String cookie, {
    VideoWebViewRunner? webView,
  }) async {
    final headers = {
      'User-Agent': VideoHttp.uaIphone,
      'Referer': _referer,
      if (cookie.isNotEmpty) 'Cookie': cookie,
    };
    final pageUrl = (await _resolvePageUrl(
      link.url,
      headers,
    )).replaceAll('/fw/long-video/', '/fw/photo/');
    final response = await http.request(pageUrl, headers: headers);
    http.requireSuccess(response, '获取快手作品页面');

    final initRaw = http.extractInlineJson(response.body, 'window.INIT_STATE');
    if (initRaw == null) {
      throw const VideoParseException(
        VideoParseErrorKind.unknown,
        '快手页面里没有作品数据，可能已删除、被风控或页面改版',
      );
    }
    final photo = _findPhoto(initRaw);

    final title = jsonField(photo, 'caption');
    final videoUrl = _firstUrl(jsonFieldList(photo, 'mainMvUrls'));
    final coverUrl = _firstUrl(jsonFieldList(photo, 'coverUrls'));
    final imageUrls = _atlasImageUrls(
      jsonFieldMap(jsonFieldMap(photo, 'ext_params'), 'atlas'),
    );

    final medias = <VideoMedia>[];
    if (videoUrl != null) {
      medias.add(
        VideoMedia(
          url: secureUrl(videoUrl),
          kind: VideoMediaKind.video,
          fileName: '${videoFileBase(title, _fallbackName(link.id))}.mp4',
          headers: headers,
        ),
      );
    }
    for (var index = 0; index < imageUrls.length; index++) {
      medias.add(
        VideoMedia(
          url: secureUrl(imageUrls[index]),
          kind: VideoMediaKind.image,
          fileName:
              '${videoFileBase(title, _fallbackName(link.id))}_${index + 1}.jpg',
          headers: headers,
        ),
      );
    }

    return VideoParseResult(
      platform: platform,
      title: title,
      author: jsonField(photo, 'userName').replaceAll('\u3164', '').trim(),
      authorId: jsonField(photo, 'userId'),
      avatar: jsonField(photo, 'headUrl'),
      cover: secureUrl(coverUrl ?? ''),
      text: title,
      timestampSeconds: jsonFieldInt(photo, 'timestamp') ~/ 1000,
      url: link.url,
      medias: medias,
    );
  }

  Future<String> _resolvePageUrl(
    String url,
    Map<String, String> headers,
  ) async {
    final normalized = url.startsWith('http') ? url : 'https://$url';
    final expanded = await http.expandRedirect(normalized, headers: headers);
    return expanded == null || expanded.isEmpty ? normalized : expanded;
  }

  Map<String, dynamic> _findPhoto(String initRaw) {
    final Map<String, dynamic> initState;
    try {
      initState = jsonMap(jsonDecode(initRaw)) ?? const {};
    } catch (error) {
      throw VideoParseException(
        VideoParseErrorKind.unknown,
        '快手页面数据解析失败',
        cause: error,
      );
    }
    for (final value in initState.values) {
      final photo = jsonFieldMap(jsonMap(value), 'photo');
      if (photo != null) return photo;
    }
    throw const VideoParseException(
      VideoParseErrorKind.unknown,
      '快手页面里没有作品数据，页面可能已改版',
    );
  }

  List<String> _atlasImageUrls(Map<String, dynamic>? atlas) {
    if (atlas == null) return const [];
    final cdnList = jsonFieldList(atlas, 'cdnList');
    final cdn = cdnList == null || cdnList.isEmpty
        ? ''
        : jsonField(jsonMap(cdnList.first), 'cdn');
    final routes = jsonFieldList(atlas, 'list');
    if (cdn.isEmpty || routes == null) return const [];
    return [
      for (final route in routes)
        if (route is String && route.isNotEmpty) 'https://$cdn/$route',
    ];
  }

  String? _firstUrl(List<dynamic>? nodes) {
    if (nodes == null) return null;
    for (final node in nodes) {
      final url = jsonField(jsonMap(node), 'url');
      if (url.isNotEmpty) return url;
    }
    return null;
  }

  String _fallbackName(String id) =>
      'kuaishou_${id.isEmpty ? DateTime.now().millisecondsSinceEpoch.toRadixString(36) : id}';
}
