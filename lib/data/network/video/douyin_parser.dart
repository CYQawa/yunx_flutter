/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'douyin_scripts.dart';
import 'video_http.dart';
import 'video_json.dart';
import 'video_link_parser.dart';
import 'video_models.dart';
import 'video_naming.dart';
import 'video_parser.dart';
import 'video_platform.dart';
import 'video_webview.dart';

/// 抖音（视频 + 图文/图集）。
///
/// 2026-10 起分享页的纯 HTTP SSR 路线会被 `byted_acrawler` 挑战拦住，主路线改为
/// **隐藏 WebView 真跑页面**，从页面自己的详情 XHR / SSR / DOM 取数；HTTP + `_ROUTER_DATA`
/// 只作为兜底保留，与 Kotlin 原版一致。
class DouyinParser extends VideoParser {
  DouyinParser({required this.http});

  final VideoHttp http;

  static const _ttwidRegisterUrl =
      'https://ttwid.bytedance.com/ttwid/union/register/';
  static const _iesdouyinReferer = 'https://www.iesdouyin.com/';
  static const _playRatios = ['1080p', '720p', '540p', '360p'];
  static final _typeRegex = RegExp(r'/(?:share/)?(video|note|slides)/');
  static final _videoIdRegex = RegExp(r'[?&]video_id=([^&\s]+)');
  static final _contentRangeTotalRegex = RegExp(r'/(\d+)\s*$');

  String? _cachedTtwid;

  @override
  VideoPlatform get platform => VideoPlatform.douyin;

  @override
  Future<VideoParseResult> parse(
    DetectedVideoLink link,
    String cookie, {
    VideoWebViewRunner? webView,
  }) async {
    if (webView != null) {
      final payload = await _fetchViaWebView(link, webView);
      if (payload != null) return _buildFromWebView(link, payload);
    }

    final shareUrl = _buildShareUrl(link);
    final data = await _fetchWorkData(link, shareUrl, cookie);
    final mediaHeaders = _buildMediaHeaders(shareUrl);

    final title = jsonFieldAny(data, const ['desc']);
    final medias = <VideoMedia>[];
    var cover = '';
    final images = jsonFieldListAny(data, const ['images']);
    final video = jsonFieldMapAny(data, const ['video']);
    if (images != null && images.isNotEmpty) {
      var index = 0;
      for (final raw in images) {
        final image = jsonMap(raw);
        if (image == null) continue;
        final url = _firstUrl(image);
        if (url.isEmpty) continue;
        if (cover.isEmpty) cover = url;
        index += 1;
        medias.add(
          VideoMedia(
            url: url,
            kind: VideoMediaKind.image,
            fileName: '${_safeTitle(title, 'douyin_${link.id}')}_$index.jpg',
            quality: '原图',
            headers: mediaHeaders,
          ),
        );
      }
    } else if (video != null) {
      final resolved = await _resolveVideo(video, mediaHeaders);
      if (resolved != null) {
        cover = _firstUrl(jsonFieldMap(video, 'cover'));
        medias.add(
          VideoMedia(
            url: resolved.url,
            kind: VideoMediaKind.video,
            fileName: '${_safeTitle(title, 'douyin_${link.id}')}.mp4',
            size: resolved.size,
            headers: resolved.headers,
          ),
        );
      }
    }

    final author = jsonFieldMapAny(data, const ['author']);
    return VideoParseResult(
      platform: platform,
      title: title,
      author: author == null ? '' : jsonField(author, 'nickname'),
      // 只用 uid（纯数字）；sec_uid 是长串，不是用户 ID。
      authorId: author == null ? '' : jsonField(author, 'uid'),
      avatar: _firstUrl(
        jsonFieldMapAny(author, const ['avatar_thumb', 'avatar_medium']),
      ),
      cover: cover,
      text: title,
      timestampSeconds: jsonFieldIntAny(data, const [
        'create_time',
        'createTime',
      ]),
      url: link.url,
      medias: medias,
    );
  }

  // ------------------------------------------------------------------ 分享页

  Future<Map<String, dynamic>> _fetchWorkData(
    DetectedVideoLink link,
    String shareUrl,
    String cookie,
  ) async {
    Object? lastError;
    for (var attempt = 0; attempt <= 1; attempt++) {
      final ttwid = attempt == 0 ? await _ensureTtwid() : await _renewTtwid();
      final cookieHeader = cookie.isEmpty ? ttwid : '$ttwid; $cookie';
      try {
        final html = await http.getText(
          shareUrl,
          headers: {
            'User-Agent': VideoHttp.uaIphone,
            'Referer': _iesdouyinReferer,
            'Cookie': cookieHeader,
          },
          what: '获取抖音作品页面',
        );
        final routerJson = http.extractInlineJson(html, 'window._ROUTER_DATA');
        if (routerJson == null) {
          throw const VideoParseException(
            VideoParseErrorKind.unknown,
            '抖音页面里没有 _ROUTER_DATA',
          );
        }
        return _extractVideoData(routerJson, link.id);
      } on VideoParseException catch (error) {
        lastError = error;
        if (error.kind != VideoParseErrorKind.unknown || attempt == 1) {
          rethrow;
        }
      }
    }
    if (lastError is VideoParseException) throw lastError;
    throw const VideoParseException(VideoParseErrorKind.unknown, '抖音作品解析失败');
  }

  Map<String, dynamic> _extractVideoData(String routerJson, String expectedId) {
    final Map<String, dynamic> router;
    try {
      router = jsonMap(jsonDecode(routerJson)) ?? const {};
    } catch (error) {
      throw VideoParseException(
        VideoParseErrorKind.unknown,
        '抖音页面数据 JSON 无效',
        cause: error,
      );
    }
    final loaderData = jsonFieldMap(router, 'loaderData');
    if (loaderData == null) {
      throw const VideoParseException(
        VideoParseErrorKind.unknown,
        '抖音页面缺少 loaderData',
      );
    }
    final page =
        jsonFieldMap(loaderData, 'video_(id)/page') ??
        jsonFieldMap(loaderData, 'note_(id)/page');
    if (page == null) {
      throw const VideoParseException(
        VideoParseErrorKind.unknown,
        '抖音页面缺少作品数据节点',
      );
    }
    final videoInfoRes = jsonFieldMapAny(page, const [
      'videoInfoRes',
      'video_info_res',
    ]);
    final itemList = jsonFieldListAny(videoInfoRes, const [
      'item_list',
      'itemList',
    ]);
    if (itemList != null && itemList.isNotEmpty) {
      final item = jsonMap(itemList.first);
      if (item != null) return item;
    }
    final echoedId = jsonFieldAny(page, const ['itemId', 'item_id']);
    final detail =
        'videoInfoRes=${videoInfoRes == null ? '缺失' : '存在'}, '
        'item_list=${itemList == null ? '缺失' : '长度 ${itemList.length}'}, '
        'itemId=${echoedId.isEmpty ? '缺失' : echoedId}, '
        '请求 id=$expectedId, isSpider=${jsonBool(page['isSpider'])}';
    throw VideoParseException(
      VideoParseErrorKind.unknown,
      '抖音没有返回作品数据（$detail）',
    );
  }

  // ------------------------------------------------------------------ 隐藏 WebView

  Future<_DouyinWebPayload?> _fetchViaWebView(
    DetectedVideoLink link,
    VideoWebViewRunner webView,
  ) async {
    final type = _pathType(link);
    final json = await webView.loadAndExtract(
      url: 'https://www.douyin.com/$type/${link.id}',
      userAgent: VideoHttp.uaChrome,
      readyCheckJs: douyinReadyCheckJs,
      extractJs: douyinExtractJs,
      timeout: const Duration(seconds: 40),
      extraDocumentStartJs: [douyinXhrDetailHookJs],
    );
    if (json == null || json.isEmpty) return null;
    final Map<String, dynamic> obj;
    try {
      obj = jsonMap(jsonDecode(json)) ?? const {};
    } catch (_) {
      return null;
    }
    final error = jsonField(obj, 'error');
    if (error.isNotEmpty) return null;
    final images = [
      for (final item in jsonList(obj['images']) ?? const [])
        if (jsonString(item).isNotEmpty) jsonString(item),
    ];
    final motions = [
      for (final item in jsonList(obj['motions']) ?? const []) jsonString(item),
    ];
    final video = jsonField(obj, 'video');
    if (images.isEmpty && video.isEmpty) return null;
    var timestamp = jsonFieldInt(obj, 'createTime');
    if (timestamp > 10000000000) timestamp ~/= 1000;
    return _DouyinWebPayload(
      title: jsonField(obj, 'title'),
      author: jsonField(obj, 'author'),
      authorId: jsonField(obj, 'uid'),
      timestampSeconds: timestamp,
      images: images,
      video: video,
      cover: jsonField(obj, 'cover'),
      motions: motions,
      text: jsonField(obj, 'desc'),
    );
  }

  VideoParseResult _buildFromWebView(
    DetectedVideoLink link,
    _DouyinWebPayload payload,
  ) {
    final mediaHeaders = _buildMediaHeaders('https://www.douyin.com/');
    final base = _safeTitle(payload.title, 'douyin_${link.id}');
    final medias = <VideoMedia>[];
    if (payload.images.isNotEmpty) {
      for (var index = 0; index < payload.images.length; index++) {
        final url = payload.images[index];
        final motion = index < payload.motions.length
            ? payload.motions[index]
            : '';
        final isMotion = motion.isNotEmpty;
        medias.add(
          VideoMedia(
            url: url,
            kind: VideoMediaKind.image,
            // 动图下载后是动态照片 JPEG，扩展名要按产物给。
            fileName:
                '${base}_${index + 1}'
                '${isMotion ? '.jpg' : '.${videoImageExtension(url)}'}',
            headers: mediaHeaders,
            quality: isMotion ? '动图' : '',
            motionUrl: motion,
          ),
        );
      }
    } else {
      medias.add(
        VideoMedia(
          url: payload.video,
          kind: VideoMediaKind.video,
          fileName: '$base.mp4',
          headers: mediaHeaders,
        ),
      );
    }
    return VideoParseResult(
      platform: platform,
      title: payload.title,
      author: payload.author,
      authorId: payload.authorId,
      timestampSeconds: payload.timestampSeconds,
      cover: payload.cover.isNotEmpty
          ? payload.cover
          : (payload.images.isEmpty ? '' : payload.images.first),
      text: payload.text.isNotEmpty ? payload.text : payload.title,
      url: link.url,
      medias: medias,
    );
  }

  // ------------------------------------------------------------------ HTTP 兜底

  String _pathType(DetectedVideoLink link) {
    final match = _typeRegex.firstMatch(link.url);
    return match?.group(1) == 'note' ? 'note' : 'video';
  }

  String _buildShareUrl(DetectedVideoLink link) {
    return 'https://www.iesdouyin.com/share/${_pathType(link)}/${link.id}/';
  }

  Map<String, String> _buildMediaHeaders(String referer) => {
    'User-Agent': VideoHttp.uaIphone,
    'Referer': referer,
  };

  Future<_ResolvedMedia?> _resolveVideo(
    Map<String, dynamic> video,
    Map<String, String> mediaHeaders,
  ) async {
    final playAddr = jsonFieldMapAny(video, const ['play_addr', 'playAddr']);
    final token = _extractPlayToken(playAddr);
    if (token != null) {
      final probed = await _probePlay(token, mediaHeaders);
      if (probed != null) return probed;
    }
    final fallback = _firstUrl(playAddr).replaceAll('playwm', 'play');
    if (fallback.isEmpty) return null;
    return _ResolvedMedia(fallback, -1, mediaHeaders);
  }

  String? _extractPlayToken(Map<String, dynamic>? playAddr) {
    final uri = jsonFieldAny(playAddr, const ['uri']);
    if (uri.isNotEmpty) return uri;
    final urlList = jsonFieldListAny(playAddr, const ['url_list', 'urlList']);
    if (urlList == null) return null;
    for (final raw in urlList) {
      final videoId = _videoIdRegex.firstMatch(jsonString(raw))?.group(1);
      if (videoId != null && videoId.isNotEmpty) return videoId;
    }
    return null;
  }

  Future<_ResolvedMedia?> _probePlay(
    String videoId,
    Map<String, String> mediaHeaders,
  ) async {
    _ResolvedMedia? best;
    for (final ratio in _playRatios) {
      final url =
          'https://aweme.snssdk.com/aweme/v1/play/?video_id=$videoId'
          '&ratio=$ratio';
      try {
        final response = await http.request(
          url,
          headers: {...mediaHeaders, 'Range': 'bytes=0-1'},
        );
        if (response.status < 200 || response.status > 299) continue;
        final size = _extractResponseSize(response);
        if (size <= 0) continue;
        final candidate = _ResolvedMedia(response.finalUrl, size, mediaHeaders);
        if (best == null || candidate.size > best.size) best = candidate;
      } on VideoParseException {
        continue;
      }
    }
    return best;
  }

  int _extractResponseSize(VideoRawResponse response) {
    final contentRangeValues = response.headerValues('Content-Range');
    final contentRange = contentRangeValues.isEmpty
        ? ''
        : contentRangeValues.first;
    final total = _contentRangeTotalRegex.firstMatch(contentRange)?.group(1);
    if (total != null) {
      final parsed = int.tryParse(total);
      if (parsed != null) return parsed;
    }
    return int.tryParse(response.header('Content-Length')?.trim() ?? '') ?? 0;
  }

  // ------------------------------------------------------------------ ttwid

  Future<String> _ensureTtwid() async {
    final cached = _cachedTtwid;
    if (cached != null) return cached;
    final registered = await _registerTtwid();
    _cachedTtwid = registered;
    return registered;
  }

  Future<String> _renewTtwid() async {
    _cachedTtwid = null;
    final registered = await _registerTtwid();
    _cachedTtwid = registered;
    return registered;
  }

  Future<String> _registerTtwid() async {
    const body =
        '{"region":"cn","aid":1768,"needFid":false,'
        '"service":"www.iesdouyin.com","union":true,"fid":""}';
    final response = await http.request(
      _ttwidRegisterUrl,
      method: 'POST',
      headers: {'User-Agent': VideoHttp.uaIphone, 'Referer': _iesdouyinReferer},
      body: body,
      contentType: 'application/json',
    );
    if (response.status < 200 || response.status > 299) {
      throw VideoParseException(
        VideoParseErrorKind.unknown,
        '抖音匿名 ttwid 注册失败（HTTP ${response.status}）',
      );
    }
    final registered = _ttwidFromResponse(response);
    String? fromCallback;
    try {
      final redirectUrl = jsonField(
        jsonMap(jsonDecode(response.body)),
        'redirect_url',
      );
      if (redirectUrl.isNotEmpty) {
        fromCallback = await _callbackTtwid(redirectUrl);
      }
    } catch (_) {
      // 参考实现同样尽力而为，失败不影响本次解析。
    }
    final ttwid = fromCallback ?? registered;
    if (ttwid == null) {
      throw const VideoParseException(
        VideoParseErrorKind.unknown,
        '抖音匿名 ttwid 注册没有返回 Cookie',
      );
    }
    return ttwid;
  }

  Future<String?> _callbackTtwid(String url) async {
    try {
      final response = await http.request(
        url,
        headers: {
          'User-Agent': VideoHttp.uaIphone,
          'Referer': _iesdouyinReferer,
        },
        followRedirects: false,
      );
      return _ttwidFromResponse(response);
    } on VideoParseException {
      return null;
    }
  }

  String? _ttwidFromResponse(VideoRawResponse response) {
    for (final cookie in response.headerValues('Set-Cookie')) {
      final match = RegExp(r'ttwid=([^;]+)').firstMatch(cookie);
      final value = match?.group(1);
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  // ------------------------------------------------------------------ 工具

  String _firstUrl(Map<String, dynamic>? node) {
    final urlList = jsonFieldListAny(node, const ['url_list', 'urlList']);
    if (urlList == null) return '';
    for (final raw in urlList) {
      final url = jsonString(raw);
      if (url.isNotEmpty) return url;
    }
    return '';
  }

  String _safeTitle(String title, String fallback) =>
      videoFileBase(title, fallback);
}

class _ResolvedMedia {
  const _ResolvedMedia(this.url, this.size, this.headers);

  final String url;
  final int size;
  final Map<String, String> headers;
}

class _DouyinWebPayload {
  const _DouyinWebPayload({
    required this.title,
    required this.author,
    required this.authorId,
    required this.timestampSeconds,
    required this.images,
    required this.video,
    required this.cover,
    required this.motions,
    required this.text,
  });

  final String title;
  final String author;
  final String authorId;
  final int timestampSeconds;
  final List<String> images;
  final String video;
  final String cover;
  final List<String> motions;
  final String text;
}
