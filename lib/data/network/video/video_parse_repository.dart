/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../../auth/account_repository.dart';
import 'video_http.dart';
import 'video_json.dart';
import 'video_link_parser.dart';
import 'video_models.dart';
import 'video_parsers.dart';
import 'video_platform.dart';
import 'video_webview.dart';

/// 视频链接解析仓库：识别链接 → 展开短链 → 按账号取 Cookie → 交给解析器。
class VideoParseRepository {
  VideoParseRepository({
    required this.accounts,
    VideoParsers? parsers,
    VideoHttp? http,
  }) : parsers = parsers ?? VideoParsers(http: http),
       _http = http ?? parsers?.http ?? VideoHttp();

  final AccountRepository accounts;
  final VideoParsers parsers;
  final VideoHttp _http;

  /// 从任意文本里识别并解析视频；识别不到视频链接返回 null。
  Future<VideoParseResult?> parse(
    String text, {
    VideoWebViewRunner? webView,
  }) async {
    final link = VideoLinkParser.parse(text);
    if (link == null) return null;
    return parseLink(link, webView: webView);
  }

  Future<VideoParseResult> parseLink(
    DetectedVideoLink link, {
    VideoWebViewRunner? webView,
  }) async {
    final resolved = link.isShortLink ? await _expandShortLink(link) : link;
    final parser = parsers.of(resolved.platform);
    if (parser == null) {
      throw VideoParseException(
        VideoParseErrorKind.unsupported,
        '暂不支持解析 ${resolved.platform.displayName}',
      );
    }

    final account = await accountFor(resolved.platform);
    final cookie = account?.cookie ?? '';
    try {
      final result = await parser.parse(resolved, cookie, webView: webView);
      // 平台解析器常把短链展开成 CDN / 中间页地址；结果里保留用户原始链接，
      // 收藏、解析历史和「复制链接」都应拿到用户能再次打开的地址。
      return _withSecureMediaUrls(result).copyWith(url: link.url);
    } on VideoParseException {
      rethrow;
    } catch (error) {
      throw VideoParseException(
        VideoParseErrorKind.unknown,
        '解析失败，请稍后重试',
        cause: error,
      );
    }
  }

  /// 当前生效账号（主账号优先），未登录返回 null。
  Future<Account?> accountFor(VideoPlatform platform) async {
    final rows = await accounts.byPlatform(platform.accountPlatform);
    if (rows.isEmpty) return null;
    return rows.firstWhere(
      (account) => account.isPrimary,
      orElse: () => rows.first,
    );
  }

  Future<DetectedVideoLink> _expandShortLink(DetectedVideoLink link) async {
    var current = link;
    for (var attempt = 0; attempt < 5; attempt++) {
      final next = await _http.expandRedirect(
        current.url,
        headers: {
          'User-Agent': switch (current.platform) {
            VideoPlatform.douyin ||
            VideoPlatform.kuaishou => VideoHttp.uaIphone,
            _ => VideoHttp.uaChrome,
          },
        },
      );
      if (next == null || next.isEmpty) return current;
      final reidentified = VideoLinkParser.parse(next);
      if (reidentified == null) return current.copyWith(url: next);
      if (!reidentified.isShortLink) return reidentified;
      current = reidentified;
    }
    return current;
  }

  /// 所有平台都从这一个出口出结果，统一把直链归一化成 https。
  VideoParseResult _withSecureMediaUrls(VideoParseResult result) {
    return result.copyWith(
      medias: [
        for (final media in result.medias)
          media.copyWith(
            url: secureUrl(media.url),
            audioUrl: secureUrl(media.audioUrl),
          ),
      ],
    );
  }
}
