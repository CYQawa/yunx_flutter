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

/// Pixiv 插画/漫画：两个公开 ajax 接口取每页原图。
///
/// 匿名也能解析一部分公开作品，R18 / 受限作品需要登录。`i.pximg.net` 有防盗链，
/// 所以媒体请求头必须带 `Referer: https://www.pixiv.net/`。
class PixivParser extends VideoParser {
  PixivParser({required this.http});

  final VideoHttp http;

  static const _referer = 'https://www.pixiv.net/';

  @override
  VideoPlatform get platform => VideoPlatform.pixiv;

  Map<String, String> _apiHeaders(String cookie) => {
    'User-Agent': VideoHttp.uaChrome,
    'Referer': _referer,
    'Accept': 'application/json',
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
      // 必须不跟随重定向：未登录时会 302 到明文 http，跟随后会被网络策略拦下，
      // 此时「探测失败即放行」会把游客误判成已登录。
      final response = await http.request(
        'https://www.pixiv.net/dashboard/works',
        headers: _apiHeaders(cookie),
        followRedirects: false,
      );
      if (response.status < 300 || response.status > 399) return '';
      final location = response.header('Location') ?? '';
      final loginWall =
          location.contains('return_to=') ||
          location.contains('/login') ||
          location.contains('accounts.pixiv.net');
      return loginWall ? null : '';
    } catch (_) {
      // 探测本身失败（网络不通 / 被墙 / 超时）一律放行。
      return '';
    }
  }

  @override
  Future<VideoParseResult> parse(
    DetectedVideoLink link,
    String cookie, {
    VideoWebViewRunner? webView,
  }) async {
    final info = await http.getJson(
      'https://www.pixiv.net/ajax/illust/${link.id}',
      headers: _apiHeaders(cookie),
      what: '获取 Pixiv 作品信息',
    );
    if (jsonBool(info['error'])) {
      final message = jsonField(info, 'message');
      final lower = message.toLowerCase();
      final needsLogin = lower.contains('login') || lower.contains('session');
      final kind = lower.contains('not found')
          ? VideoParseErrorKind.notFound
          : (needsLogin || cookie.isEmpty)
          ? VideoParseErrorKind.unsupported
          : VideoParseErrorKind.blocked;
      final hint = needsLogin
          ? 'Pixiv 登录态已失效，请重新登录或更新 Cookie'
          : kind == VideoParseErrorKind.unsupported
          ? 'Pixiv 需要登录后才能查看该作品，请粘贴浏览器 Cookie'
          : 'Pixiv 返回错误：$message';
      throw VideoParseException(kind, hint);
    }

    final body = jsonFieldMap(info, 'body');
    if (body == null) {
      throw const VideoParseException(
        VideoParseErrorKind.unknown,
        'Pixiv 没有返回作品数据',
      );
    }
    if (jsonFieldInt(body, 'illustType') == 2) {
      throw const VideoParseException(
        VideoParseErrorKind.unsupported,
        'Pixiv 动图（ugoira）暂不支持解析',
      );
    }

    final pages = jsonFieldList(
      await http.getJson(
        'https://www.pixiv.net/ajax/illust/${link.id}/pages',
        headers: _apiHeaders(cookie),
        what: '获取 Pixiv 作品分页',
      ),
      'body',
    );

    final title = jsonField(body, 'illustTitle').isNotEmpty
        ? jsonField(body, 'illustTitle')
        : jsonField(body, 'title');
    final fileBase = videoFileBase(title, 'pixiv_${link.id}');
    final headers = _mediaHeaders(cookie);
    final medias = <VideoMedia>[];
    if (pages != null) {
      for (var index = 0; index < pages.length; index++) {
        final urls = jsonFieldMap(jsonMap(pages[index]), 'urls');
        final original = jsonField(urls, 'original');
        if (original.isEmpty) continue;
        medias.add(
          VideoMedia(
            url: secureUrl(original),
            kind: VideoMediaKind.image,
            fileName: '${fileBase}_${index + 1}.${videoExtensionOf(original)}',
            headers: headers,
            quality: '原图',
          ),
        );
      }
    }
    if (medias.isEmpty) {
      final original = jsonField(jsonFieldMap(body, 'urls'), 'original');
      if (original.isNotEmpty) {
        medias.add(
          VideoMedia(
            url: secureUrl(original),
            kind: VideoMediaKind.image,
            fileName: '$fileBase.${videoExtensionOf(original)}',
            headers: headers,
            quality: '原图',
          ),
        );
      }
    }
    if (medias.isEmpty) {
      throw const VideoParseException(
        VideoParseErrorKind.notFound,
        'Pixiv 作品里没有可下载的图片',
      );
    }

    return VideoParseResult(
      platform: platform,
      title: title,
      author: jsonField(body, 'userName'),
      authorId: jsonField(body, 'userId'),
      cover: medias.first.url,
      text: jsonField(body, 'description'),
      timestampSeconds: _parseCreateDate(jsonField(body, 'createDate')),
      url: 'https://www.pixiv.net/artworks/${link.id}',
      medias: medias,
    );
  }

  int _parseCreateDate(String text) {
    final parsed = DateTime.tryParse(text);
    return parsed == null ? 0 : parsed.millisecondsSinceEpoch ~/ 1000;
  }
}
