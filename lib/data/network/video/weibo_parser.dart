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

/// 微博：手机站 JSON 接口 / 视频组件接口，产出视频与九宫格原图。
class WeiboParser extends VideoParser {
  WeiboParser({required this.http});

  final VideoHttp http;

  static const _referer = 'https://weibo.com/';

  @override
  VideoPlatform get platform => VideoPlatform.weibo;

  @override
  Future<VideoParseResult> parse(
    DetectedVideoLink link,
    String cookie, {
    VideoWebViewRunner? webView,
  }) async {
    return switch (link.kind) {
      'status' => _parseWeiboStatus(link, link.id, cookie),
      // tv 链接里是 mid：先 mid → id，再按 status 处理
      'tv' => _parseWeiboStatus(link, _mid2id(link.id), cookie),
      'fid' => _parseVideoFid(link, cookie),
      _ => throw VideoParseException(
        VideoParseErrorKind.unsupported,
        '暂不支持这种微博链接类型：${link.kind}',
      ),
    };
  }

  Future<VideoParseResult> _parseWeiboStatus(
    DetectedVideoLink link,
    String weiboId,
    String cookie,
  ) async {
    final headers = {
      'accept': 'application/json, text/plain, */*',
      'referer': 'https://m.weibo.cn/detail/$weiboId',
      'origin': 'https://m.weibo.cn',
      'x-requested-with': 'XMLHttpRequest',
      'mweibo-pwa': '1',
      'sec-fetch-site': 'same-origin',
      'sec-fetch-mode': 'cors',
      'sec-fetch-dest': 'empty',
      'User-Agent': VideoHttp.uaChrome,
      if (cookie.isNotEmpty) 'Cookie': cookie,
    };
    final url =
        'https://m.weibo.cn/statuses/show?id=$weiboId'
        '&_=${DateTime.now().millisecondsSinceEpoch}';
    // 不跟随重定向：跟随时会被 302 到登录/验证页，既拿不到 JSON 又会把 Cookie 发给二跳域名。
    final response = await http.request(
      url,
      headers: headers,
      followRedirects: false,
    );
    if (response.status != 200) {
      throw switch (response.status) {
        403 || 418 || 429 => VideoParseException(
          VideoParseErrorKind.blocked,
          '微博风控拦截了本次请求（HTTP ${response.status}），请稍后重试',
        ),
        404 || 410 => VideoParseException(
          VideoParseErrorKind.notFound,
          '微博内容不存在或已删除（HTTP ${response.status}）',
        ),
        _ => VideoParseException(
          VideoParseErrorKind.unknown,
          '获取微博内容失败（HTTP ${response.status}）',
        ),
      };
    }
    final contentType = response.header('content-type')?.toLowerCase() ?? '';
    if (!contentType.contains('application/json')) {
      throw VideoParseException(
        VideoParseErrorKind.blocked,
        '微博返回的不是 JSON，可能被风控换成了验证页'
        '（content-type: $contentType）',
      );
    }
    final Map<String, dynamic> json;
    try {
      json = jsonMap(jsonDecode(response.body)) ?? const {};
    } catch (error) {
      throw VideoParseException(
        VideoParseErrorKind.unknown,
        '微博内容解析失败',
        cause: error,
      );
    }
    final data = jsonFieldMap(json, 'data');
    if (data == null) {
      throw const VideoParseException(
        VideoParseErrorKind.notFound,
        '微博内容不存在、已删除或不可见',
      );
    }
    return _buildWeiboData(link, data, cookie, allowRetweet: true);
  }

  Future<VideoParseResult> _parseVideoFid(
    DetectedVideoLink link,
    String cookie,
  ) async {
    final reqUrl =
        'https://h5.video.weibo.com/api/component?page=/show/${link.id}';
    final headers = {
      'Referer': 'https://h5.video.weibo.com/show/${link.id}',
      'User-Agent': VideoHttp.uaChrome,
      if (cookie.isNotEmpty) 'Cookie': cookie,
    };
    final form = {'data': '{"Component_Play_Playinfo":{"oid":"${link.id}"}}'};
    final text = await http.postForm(
      reqUrl,
      form,
      headers: headers,
      what: '获取微博视频数据',
    );
    final Map<String, dynamic> json;
    try {
      json = jsonMap(jsonDecode(text)) ?? const {};
    } catch (error) {
      throw VideoParseException(
        VideoParseErrorKind.unknown,
        '微博视频数据解析失败',
        cause: error,
      );
    }
    final data = jsonFieldMap(
      jsonFieldMap(json, 'data'),
      'Component_Play_Playinfo',
    );
    if (data == null) {
      throw const VideoParseException(
        VideoParseErrorKind.notFound,
        '微博视频不存在或已删除',
      );
    }

    final mediaHeaders = _mediaHeaders(cookie);
    final title = jsonField(data, 'title');
    final base = videoFileBase(title, '${platform.displayName}_${link.id}');
    final reward = jsonFieldMap(data, 'reward');
    final user = jsonFieldMap(reward, 'user');
    final medias = <VideoMedia>[];

    final urls = jsonFieldMap(data, 'urls');
    String videoUrl = '';
    if (urls != null && urls.isNotEmpty) {
      videoUrl = httpsUrl(jsonField(urls, urls.keys.first));
    }
    if (videoUrl.isEmpty) {
      videoUrl = httpsUrl(jsonField(data, 'stream_url'));
    }
    if (videoUrl.isNotEmpty) {
      medias.add(
        VideoMedia(
          url: videoUrl,
          kind: VideoMediaKind.video,
          fileName: '$base.mp4',
          headers: mediaHeaders,
        ),
      );
    }

    final userId = user == null ? 0 : jsonFieldInt(user, 'id');
    return VideoParseResult(
      platform: platform,
      title: title,
      author: user == null ? '' : jsonField(user, 'name'),
      authorId: userId > 0 ? '$userId' : '',
      avatar: user == null ? '' : jsonField(user, 'profile_image_url'),
      cover: httpsUrl(jsonField(data, 'cover_image')),
      text: _cleanFidText(jsonField(data, 'text')),
      timestampSeconds: _parseRealDate(jsonField(data, 'real_date')),
      url: link.url,
      medias: medias,
    );
  }

  Future<VideoParseResult> _buildWeiboData(
    DetectedVideoLink link,
    Map<String, dynamic> data,
    String cookie, {
    required bool allowRetweet,
  }) async {
    final mediaHeaders = _mediaHeaders(cookie);
    final pageInfo = jsonFieldMap(data, 'page_info');
    final title = jsonField(pageInfo, 'title');
    final base = videoFileBase(title, '${platform.displayName}_${link.id}');

    final medias = <VideoMedia>[];
    final videoUrl = _weiboVideoUrl(pageInfo);
    if (videoUrl.isNotEmpty) {
      medias.add(
        VideoMedia(
          url: videoUrl,
          kind: VideoMediaKind.video,
          fileName: '$base.mp4',
          headers: mediaHeaders,
        ),
      );
    }

    final pics = jsonFieldList(data, 'pics');
    if (pics != null) {
      final picObjects = [
        for (final pic in pics)
          if (jsonMap(pic) != null) jsonMap(pic)!,
      ];
      // 并行 HEAD：9 图总耗时约等于最慢一张，而不是 9 轮串行。
      final picks = await Future.wait(
        picObjects.map((pic) async {
          final pick = await _resolveBestPic(pic, mediaHeaders);
          return (pic, pick);
        }),
      );
      var imageIndex = 0;
      for (final (pic, pick) in picks) {
        if (pick.url.isEmpty) continue;
        final motionUrl = httpsUrl(jsonField(pic, 'videoSrc'));
        imageIndex += 1;
        medias.add(
          VideoMedia(
            url: pick.url,
            kind: VideoMediaKind.image,
            fileName: '${base}_$imageIndex.jpg',
            size: pick.size > 0 ? pick.size : -1,
            headers: mediaHeaders,
            quality: motionUrl.isNotEmpty ? '动图' : '原图',
            motionUrl: motionUrl,
          ),
        );
      }
    }

    if (medias.isEmpty && allowRetweet) {
      final retweeted = jsonFieldMap(data, 'retweeted_status');
      if (retweeted != null) {
        return _buildWeiboData(link, retweeted, cookie, allowRetweet: false);
      }
    }

    final user = jsonFieldMap(data, 'user');
    final userId = user == null ? 0 : jsonFieldInt(user, 'id');
    final bid = jsonField(data, 'bid');
    return VideoParseResult(
      platform: platform,
      title: title,
      author: user == null ? '' : jsonField(user, 'screen_name'),
      authorId: userId > 0 ? '$userId' : '',
      avatar: user == null ? '' : jsonField(user, 'profile_image_url'),
      cover: jsonField(jsonFieldMap(pageInfo, 'page_pic'), 'url'),
      text: _cleanStatusText(jsonField(data, 'text')),
      timestampSeconds: _parseWeiboTime(jsonField(data, 'created_at')),
      url: userId > 0 && bid.isNotEmpty
          ? 'https://weibo.com/$userId/$bid'
          : link.url,
      medias: medias,
    );
  }

  String _weiboVideoUrl(Map<String, dynamic>? pageInfo) {
    final urls = jsonFieldMap(pageInfo, 'urls');
    if (urls == null) return '';
    var value = jsonField(urls, 'mp4_720p_mp4');
    if (value.isEmpty) value = jsonField(urls, 'mp4_hd_mp4');
    if (value.isEmpty) value = jsonField(urls, 'mp4_ld_mp4');
    return httpsUrl(value);
  }

  Map<String, String> _mediaHeaders(String cookie) => {
    'User-Agent': VideoHttp.uaChrome,
    'Referer': _referer,
    if (cookie.isNotEmpty) 'Cookie': cookie,
  };

  Future<({String url, int size})> _resolveBestPic(
    Map<String, dynamic> pic,
    Map<String, String> headers,
  ) async {
    final direct = <String>[
      httpsUrl(jsonField(jsonFieldMap(pic, 'largest'), 'url')),
      httpsUrl(jsonField(jsonFieldMap(pic, 'large'), 'url')),
      httpsUrl(jsonField(pic, 'url')),
    ].where((url) => url.isNotEmpty).toList();
    if (direct.isEmpty) return (url: '', size: -1);

    final candidates = <String>{};
    for (final baseUrl in direct) {
      for (final spec in const ['orj1080', 'mw2000', 'large']) {
        final rewritten = _rewriteSize(baseUrl, spec);
        if (rewritten != baseUrl) candidates.add(rewritten);
      }
      candidates.add(baseUrl);
    }

    final probed = await Future.wait(
      candidates.map(
        (url) async => (url: url, size: await _sizeOf(url, headers)),
      ),
    );
    ({String url, int size})? best;
    for (final item in probed) {
      if (item.size <= 0) continue;
      if (best == null || item.size > best.size) best = item;
    }
    return best ?? (url: direct.first, size: -1);
  }

  /// 把微博图床地址的规格段换掉；解析不出三段结构时原样返回。
  String _rewriteSize(String url, String size) {
    final spec = RegExp(r'^(https?://[^/]+)/[^/]+/(.+)$').firstMatch(url);
    if (spec != null) {
      return '${spec.group(1)}/$size/${spec.group(2)}';
    }
    final noSpec = RegExp(r'^(https?://[^/]+)/([^/?]+\.[A-Za-z0-9]+)(\?.*)?$')
        .firstMatch(url);
    if (noSpec != null) {
      return '${noSpec.group(1)}/$size/${noSpec.group(2)}'
          '${noSpec.group(3) ?? ''}';
    }
    return url;
  }

  Future<int> _sizeOf(String url, Map<String, String> headers) async {
    try {
      final response = await http
          .request(url, method: 'HEAD', headers: headers)
          .timeout(const Duration(milliseconds: 2500));
      if (response.status < 200 || response.status > 299) return -1;
      final contentType = response.header('content-type')?.toLowerCase();
      if (contentType != null && !contentType.startsWith('image/')) {
        return -1;
      }
      return int.tryParse(response.header('content-length')?.trim() ?? '') ??
          -1;
    } catch (_) {
      return -1;
    }
  }

  String _cleanStatusText(String raw) =>
      raw.replaceAll('<br />', '\n').replaceAll(RegExp('<[^>]*>'), '');

  String _cleanFidText(String raw) =>
      raw.replaceAll(RegExp('<[^>]*>'), '').replaceAll('\n\n', '').trim();

  int _parseWeiboTime(String createdAt) {
    if (createdAt.isEmpty) return 0;
    final match = RegExp(
      r'^[A-Za-z]{3}\s+([A-Za-z]{3})\s+(\d{1,2})\s+'
      r'(\d{2}):(\d{2}):(\d{2})\s+([+-]\d{4})\s+(\d{4})$',
    ).firstMatch(createdAt);
    if (match == null) return 0;
    const months = {
      'Jan': 1,
      'Feb': 2,
      'Mar': 3,
      'Apr': 4,
      'May': 5,
      'Jun': 6,
      'Jul': 7,
      'Aug': 8,
      'Sep': 9,
      'Oct': 10,
      'Nov': 11,
      'Dec': 12,
    };
    final month = months[match.group(1)] ?? 0;
    final day = int.tryParse(match.group(2) ?? '') ?? 0;
    final hour = int.tryParse(match.group(3) ?? '') ?? 0;
    final minute = int.tryParse(match.group(4) ?? '') ?? 0;
    final second = int.tryParse(match.group(5) ?? '') ?? 0;
    final zone = match.group(6) ?? '+0000';
    final year = int.tryParse(match.group(7) ?? '') ?? 0;
    if (month == 0 || day == 0 || year == 0) return 0;
    final offset = '${zone.substring(0, 3)}:${zone.substring(3, 5)}';
    final parsed = DateTime.tryParse(
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}T'
      '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}:'
      '${second.toString().padLeft(2, '0')}$offset',
    );
    return parsed == null ? 0 : parsed.millisecondsSinceEpoch ~/ 1000;
  }

  int _parseRealDate(String value) {
    if (value.isEmpty) return 0;
    if (RegExp(r'^\d+$').hasMatch(value)) {
      final number = int.tryParse(value) ?? 0;
      return number > 1000000000000 ? number ~/ 1000 : number;
    }
    final iso = value.contains(' ') ? value.replaceFirst(' ', 'T') : value;
    final parsed = DateTime.tryParse(iso);
    return parsed == null ? 0 : parsed.millisecondsSinceEpoch ~/ 1000;
  }

  String _base62Encode(int number) {
    const alphabet =
        '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
    if (number == 0) return '0';
    var value = number;
    var result = '';
    while (value > 0) {
      result = alphabet[value % 62] + result;
      value ~/= 62;
    }
    return result;
  }

  /// 微博 mid → id：整体反转、每 7 位切段、段内反转、base62 编码，非尾段不足 4 位补零。
  String _mid2id(String mid) {
    final reversed = mid.split('').reversed.join();
    if (reversed.isEmpty) return '';
    final size = (reversed.length + 6) ~/ 7;
    final chunks = <String>[];
    for (var index = 0; index < size; index++) {
      final end = (index + 1) * 7 > reversed.length
          ? reversed.length
          : (index + 1) * 7;
      final piece = reversed
          .substring(index * 7, end)
          .split('')
          .reversed
          .join();
      var encoded = _base62Encode(int.tryParse(piece) ?? 0);
      if (index < size - 1 && encoded.length < 4) {
        encoded = encoded.padLeft(4, '0');
      }
      chunks.add(encoded);
    }
    return chunks.reversed.join();
  }
}
