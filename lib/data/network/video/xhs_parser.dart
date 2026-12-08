/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:convert';

import 'video_http.dart';
import 'video_json.dart';
import 'video_link_parser.dart';
import 'video_models.dart';
import 'video_naming.dart';
import 'video_parser.dart';
import 'video_platform.dart';
import 'video_webview.dart';

/// 小红书：分享页 SSR 里的 `window.__INITIAL_STATE__`。
///
/// 未登录会被 302 到 `/login` 或 `/website-login/captcha`，必须按最终地址识别登录墙；
/// 分享链接里的 `xsec_token` 必须原样带上。
class XhsParser extends VideoParser {
  XhsParser({required this.http});

  final VideoHttp http;

  static const _xhsHome = 'https://www.xiaohongshu.com';
  static const _imageCdn = 'https://sns-img-bd.xhscdn.com';
  static const _referer = '$_xhsHome/';
  static const _accept =
      'text/html,application/xhtml+xml,application/xml;q=0.9,'
      'image/avif,image/webp,image/apng,*/*;q=0.8,'
      'application/signed-exchange;v=b3;q=0.7';
  static const _loginWallMarkers = ['/login', 'website-login', 'captcha'];
  static const _missingImageStatuses = {404, 410};
  static const _streamOrder = [
    ('h265', 'H.265'),
    ('h264', 'H.264'),
    ('av1', 'AV1'),
    ('h266', 'H.266'),
  ];

  @override
  VideoPlatform get platform => VideoPlatform.xhs;

  Map<String, String> _exploreHeaders(String cookie) => {
    'User-Agent': VideoHttp.uaChrome,
    'accept': _accept,
    'Referer': _referer,
    if (cookie.isNotEmpty) 'Cookie': cookie,
  };

  Map<String, String> _discoveryHeaders(String cookie) => {
    'User-Agent': VideoHttp.uaIphone,
    'accept': _accept,
    'Referer': _referer,
    'origin': _xhsHome,
    'x-requested-with': 'XMLHttpRequest',
    'sec-fetch-site': 'same-origin',
    'sec-fetch-mode': 'cors',
    'sec-fetch-dest': 'empty',
    if (cookie.isNotEmpty) 'Cookie': cookie,
  };

  Map<String, String> _mediaHeaders(String cookie) => {
    'User-Agent': VideoHttp.uaChrome,
    'Referer': _referer,
    if (cookie.isNotEmpty) 'Cookie': cookie,
  };

  @override
  Future<String?> validateCookie(String cookie) async {
    if (cookie.trim().isEmpty) return null;
    try {
      final response = await http.request(
        '$_xhsHome/explore',
        headers: _exploreHeaders(cookie),
      );
      if (_loginWallMarkers.any(response.finalUrl.contains)) return null;
      return '';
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
    VideoParseResult? exploreResult;
    Object? exploreError;
    try {
      exploreResult = await _parseExplorePage(link, cookie);
    } catch (error) {
      exploreError = error;
      if (error is VideoParseException &&
          error.kind == VideoParseErrorKind.unsupported) {
        rethrow;
      }
    }
    if (exploreResult != null) return exploreResult;

    try {
      return await _parseDiscoveryPage(link, cookie);
    } catch (error) {
      if (error is VideoParseException &&
          error.kind == VideoParseErrorKind.unsupported) {
        rethrow;
      }
      if (error is VideoParseException) rethrow;
      if (exploreError is VideoParseException) throw exploreError;
      throw VideoParseException(
        VideoParseErrorKind.unknown,
        '小红书笔记解析失败',
        cause: error,
      );
    }
  }

  Future<VideoParseResult> _parseExplorePage(
    DetectedVideoLink link,
    String cookie,
  ) async {
    final html = await _fetchPage(
      '$_xhsHome/explore/${link.id}${_queryOf(link)}',
      _exploreHeaders(cookie),
    );
    final state = _extractInitialState(html);
    final note = jsonFieldMap(
      jsonFieldMap(
        jsonFieldMap(jsonFieldMap(state, 'note'), 'noteDetailMap'),
        link.id,
      ),
      'note',
    );
    if (note == null) {
      throw const VideoParseException(
        VideoParseErrorKind.notFound,
        '小红书页面里没有该笔记数据',
      );
    }
    return _buildFromExplore(note, link, cookie);
  }

  Future<VideoParseResult> _parseDiscoveryPage(
    DetectedVideoLink link,
    String cookie,
  ) async {
    final html = await _fetchPage(
      '$_xhsHome/discovery/item/${link.id}${_queryOf(link)}',
      _discoveryHeaders(cookie),
    );
    return _buildFromDiscovery(_extractInitialState(html), link, cookie);
  }

  Future<String> _fetchPage(String url, Map<String, String> headers) async {
    final response = await http.request(url, headers: headers);
    http.requireSuccess(response, '获取小红书笔记');
    if (_loginWallMarkers.any(response.finalUrl.contains)) {
      throw const VideoParseException(
        VideoParseErrorKind.unsupported,
        '小红书要求登录后才能查看笔记内容，请先到「账号」页登录小红书',
      );
    }
    return response.body;
  }

  Map<String, dynamic> _extractInitialState(String html) {
    final raw = http.extractInlineJson(html, 'window.__INITIAL_STATE__');
    if (raw == null) {
      throw const VideoParseException(
        VideoParseErrorKind.unknown,
        '小红书页面里没有笔记数据（可能被风控拦截或页面改版）',
      );
    }
    try {
      // 这段 JSON 里混有裸 undefined，必须先替换成 null。
      return jsonMap(jsonDecode(raw.replaceAll('undefined', 'null'))) ??
          const {};
    } catch (error) {
      throw VideoParseException(
        VideoParseErrorKind.unknown,
        '小红书页面数据解析失败',
        cause: error,
      );
    }
  }

  String _queryOf(DetectedVideoLink link) {
    final index = link.url.indexOf('?');
    if (index < 0) return '';
    final query = link.url.substring(index + 1);
    return query.isEmpty ? '' : '?$query';
  }

  Future<VideoParseResult> _buildFromExplore(
    Map<String, dynamic> note,
    DetectedVideoLink link,
    String cookie,
  ) async {
    final mediaHeaders = _mediaHeaders(cookie);
    final title = jsonField(note, 'title');
    final base = videoFileBase(title, '${platform.displayName}_${link.id}');
    final rawImages = _imageUrls(
      jsonFieldList(note, 'imageList'),
      (item) => jsonField(item, 'urlDefault').isNotEmpty
          ? jsonField(item, 'urlDefault')
          : jsonField(item, 'url'),
    );
    final video = _pickVideo(note);

    final medias = <VideoMedia>[];
    var cover = '';
    var notice = '';
    if (video != null) {
      cover = _watermarkFreeOrRaw(rawImages.isEmpty ? '' : rawImages.first);
      medias.add(
        VideoMedia(
          url: video.url,
          kind: VideoMediaKind.video,
          fileName: '$base.mp4',
          headers: mediaHeaders,
          quality: video.quality,
        ),
      );
    } else if (_isVideoNote(note)) {
      throw const VideoParseException(
        VideoParseErrorKind.unknown,
        '小红书视频笔记没有取到视频直链'
        '（笔记里有 video 字段，但 media.stream 里没有可用地址）',
      );
    } else {
      final images = await _resolveImages(rawImages, mediaHeaders);
      for (var index = 0; index < images.urls.length; index++) {
        medias.add(
          VideoMedia(
            url: images.urls[index],
            kind: VideoMediaKind.image,
            fileName: '${base}_${index + 1}.jpg',
            headers: mediaHeaders,
            quality: '原图',
          ),
        );
      }
      notice = images.notice;
    }

    return VideoParseResult(
      platform: platform,
      title: title,
      author: jsonField(jsonFieldMap(note, 'user'), 'nickname'),
      authorId: _authorId(jsonFieldMap(note, 'user')),
      avatar: jsonField(jsonFieldMap(note, 'user'), 'avatar'),
      cover: cover,
      text: jsonField(note, 'desc'),
      timestampSeconds: jsonFieldInt(note, 'time') ~/ 1000,
      url: link.url,
      medias: medias,
      notice: notice,
    );
  }

  Future<VideoParseResult> _buildFromDiscovery(
    Map<String, dynamic> state,
    DetectedVideoLink link,
    String cookie,
  ) async {
    final noteRoot = jsonFieldMap(state, 'noteData');
    if (noteRoot == null) {
      throw const VideoParseException(
        VideoParseErrorKind.notFound,
        '小红书分享链接失效或内容已删除',
      );
    }
    final note = jsonFieldMap(jsonFieldMap(noteRoot, 'data'), 'noteData');
    if (note == null) {
      throw const VideoParseException(
        VideoParseErrorKind.notFound,
        '小红书页面里没有笔记数据（内容可能已删除）',
      );
    }

    final mediaHeaders = _mediaHeaders(cookie);
    final title = jsonField(note, 'title');
    final base = videoFileBase(title, '${platform.displayName}_${link.id}');
    final rawNoteImages = _imageUrls(
      jsonFieldList(note, 'imageList'),
      (item) => jsonField(item, 'urlDefault').isNotEmpty
          ? jsonField(item, 'urlDefault')
          : jsonField(item, 'url'),
    );
    final preload = _imageUrls(
      jsonFieldList(
        jsonFieldMap(noteRoot, 'normalNotePreloadData'),
        'imagesList',
      ),
      (item) => jsonField(item, 'urlSizeLarge').isNotEmpty
          ? jsonField(item, 'urlSizeLarge')
          : jsonField(item, 'url'),
    );
    final video = _pickVideo(note);

    final medias = <VideoMedia>[];
    var cover = '';
    var notice = '';
    if (video != null) {
      cover = _watermarkFreeOrRaw(
        (preload.isNotEmpty ? preload : rawNoteImages).first,
      );
      medias.add(
        VideoMedia(
          url: video.url,
          kind: VideoMediaKind.video,
          fileName: '$base.mp4',
          headers: mediaHeaders,
          quality: video.quality,
        ),
      );
    } else {
      final images = await _resolveImages(rawNoteImages, mediaHeaders);
      for (var index = 0; index < images.urls.length; index++) {
        medias.add(
          VideoMedia(
            url: images.urls[index],
            kind: VideoMediaKind.image,
            fileName: '${base}_${index + 1}.jpg',
            headers: mediaHeaders,
            quality: '原图',
          ),
        );
      }
      notice = images.notice;
    }

    return VideoParseResult(
      platform: platform,
      title: title,
      // discovery 形态的昵称字段是大写 N 的 nickName
      author: jsonField(jsonFieldMap(note, 'user'), 'nickName'),
      authorId: _authorId(jsonFieldMap(note, 'user')),
      avatar: jsonField(jsonFieldMap(note, 'user'), 'avatar'),
      cover: cover,
      text: jsonField(note, 'desc'),
      timestampSeconds: jsonFieldInt(note, 'time') ~/ 1000,
      url: link.url,
      medias: medias,
      notice: notice,
    );
  }

  bool _isVideoNote(Map<String, dynamic> note) =>
      jsonFieldMap(note, 'video') != null;

  ({String url, String quality})? _pickVideo(Map<String, dynamic> note) {
    final stream = jsonFieldMap(
      jsonFieldMap(jsonFieldMap(note, 'video'), 'media'),
      'stream',
    );
    if (stream == null) return null;
    for (final (key, label) in _streamOrder) {
      final list = jsonFieldList(stream, key);
      if (list == null || list.isEmpty) continue;
      final first = jsonMap(list.first);
      if (first == null) continue;
      var url = jsonField(first, 'masterUrl');
      if (url.isEmpty) url = jsonField(first, 'master_url');
      if (url.isNotEmpty) return (url: url, quality: label);
    }
    return null;
  }

  List<String> _imageUrls(
    List<dynamic>? array,
    String Function(Map<String, dynamic>) pick,
  ) {
    if (array == null) return const [];
    final result = <String>[];
    for (final raw in array) {
      final item = jsonMap(raw);
      if (item == null) continue;
      final url = pick(item);
      if (url.isNotEmpty) result.add(url);
    }
    return result;
  }

  String _authorId(Map<String, dynamic>? user) {
    if (user == null) return '';
    final userId = jsonField(user, 'userId');
    if (userId.isNotEmpty) return userId;
    for (final key in const ['redId', 'red_id', 'redIdStr', 'userNum']) {
      final value = jsonField(user, key);
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  Future<({List<String> urls, String notice})> _resolveImages(
    List<String> rawItems,
    Map<String, String> headers,
  ) async {
    if (rawItems.isEmpty) {
      return (urls: const <String>[], notice: '');
    }
    final resolved = await Future.wait(
      rawItems.map((raw) async {
        final clean = _watermarkFreeOrRaw(raw);
        if (clean == raw) return (url: raw, fallback: false);
        final missing = await _probeMissing(clean, headers);
        return missing
            ? (url: raw, fallback: true)
            : (url: clean, fallback: false);
      }),
    );
    final fallbackCount = resolved.where((item) => item.fallback).length;
    return (
      urls: resolved.map((item) => item.url).toList(),
      notice: fallbackCount <= 0
          ? ''
          : '$fallbackCount 张图片没有可用的去水印原图，已改用平台地址（可能带水印）',
    );
  }

  Future<bool> _probeMissing(String url, Map<String, String> headers) async {
    try {
      final response = await http
          .request(url, method: 'HEAD', headers: headers)
          .timeout(const Duration(seconds: 6));
      return _missingImageStatuses.contains(response.status);
    } catch (_) {
      return false;
    }
  }

  /// 把带处理规格的图片地址换算成去水印原图。
  ///
  /// 真实形状：`host/<日期桶>/<散列>/notes_pre_post/<图片ID>!<规格>`，
  /// 取「前两段之后」的完整路径，保留图片 ID 前可能存在的场景目录。
  String _watermarkFreeOrRaw(String raw) {
    if (raw.isEmpty) return raw;
    final noScheme = substringAfter(raw, '://', raw);
    final afterHost = substringAfter(noScheme, '/');
    final parts = afterHost.split('/');
    if (parts.length <= 2) return raw;
    final id = parts.sublist(2).join('/').split('!').first;
    return id.isEmpty ? raw : '$_imageCdn/$id';
  }
}
