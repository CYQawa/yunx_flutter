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

/// AcFun：作品页带 `ajaxpipe=1` 时直接内嵌 `window.videoInfo`。
///
/// 从 `currentVideoInfo.ksPlayJson` 取 m3u8 直链，交给 HLS 下载路径。
class AcFunParser extends VideoParser {
  AcFunParser({required this.http});

  final VideoHttp http;

  static const _referer = 'https://www.acfun.cn/';

  @override
  VideoPlatform get platform => VideoPlatform.acfun;

  @override
  Future<VideoParseResult> parse(
    DetectedVideoLink link,
    String cookie, {
    VideoWebViewRunner? webView,
  }) async {
    final url =
        'https://www.acfun.cn/v/ac${link.id}?quickViewId=videoInfo_new'
        '&ajaxpipe=1';
    final headers = {
      'User-Agent': VideoHttp.uaChrome,
      'Referer': _referer,
      if (cookie.isNotEmpty) 'Cookie': cookie,
    };
    final html = await http.getText(
      url,
      headers: headers,
      what: '获取 AcFun 视频信息',
    );

    final raw = http.extractInlineJson(html, 'window.videoInfo');
    if (raw == null) {
      throw const VideoParseException(
        VideoParseErrorKind.notFound,
        'AcFun 页面里没有视频数据，作品可能已删除或页面改版',
      );
    }

    final info = _decodeInfo(raw);

    final m3u8Url = _pickM3u8(info);
    if (m3u8Url == null) {
      throw const VideoParseException(
        VideoParseErrorKind.unknown,
        'AcFun 没有返回可下载的视频流',
      );
    }

    final title = jsonField(info, 'title');
    final user = jsonFieldMap(info, 'user');
    return VideoParseResult(
      platform: platform,
      title: title,
      author: user == null ? '' : jsonField(user, 'name'),
      authorId: user == null ? '' : jsonField(user, 'id'),
      cover: secureUrl(jsonField(info, 'coverUrl')),
      text: jsonField(info, 'description'),
      timestampSeconds: _parseCreateTime(jsonField(info, 'createTime')),
      url: link.url,
      medias: [
        VideoMedia(
          url: secureUrl(m3u8Url),
          kind: VideoMediaKind.video,
          fileName: '${videoFileBase(title, 'AcFun_${link.id}')}.mp4',
          isHls: true,
          headers: {
            'User-Agent': VideoHttp.uaChrome,
            'Referer': _referer,
            if (cookie.isNotEmpty) 'Cookie': cookie,
          },
          quality: '720P',
        ),
      ],
    );
  }

  /// AcFun 的内嵌 JSON 在不同页面里有单层/双层转义，逐级尝试到能解析为止。
  ///
  /// 原版固定先还原 `\\\"` → `\"`，再统一去掉 `\"`；这里保留同款顺序，同时容忍
  /// 页面只转义一层或 HTML 实体多包一层的情况。
  Map<String, dynamic> _decodeInfo(String raw) {
    final candidates = <String>{
      raw,
      http.unescapeQuotes(raw),
      http.unescapeQuotes(raw.replaceAll(r'\\"', r'\"')),
      raw.replaceAll(r'\\"', r'\"').replaceAll(r'\"', '"'),
    };
    for (final candidate in candidates) {
      try {
        final parsed = jsonMap(jsonDecode(candidate));
        if (parsed != null) return parsed;
      } catch (_) {
        continue;
      }
    }
    throw const VideoParseException(
      VideoParseErrorKind.unknown,
      'AcFun 视频数据解析失败',
    );
  }

  /// 清晰度数组通常按 4K → 360P 降序，固定取第 4 档（约 720P），不足则取首档。
  String? _pickM3u8(Map<String, dynamic> info) {
    final current = jsonFieldMap(info, 'currentVideoInfo');
    if (current == null) return null;
    Map<String, dynamic>? ksPlay = jsonFieldMap(current, 'ksPlayJson');
    if (ksPlay == null) {
      final text = jsonField(current, 'ksPlayJson');
      if (text.isNotEmpty) {
        try {
          ksPlay = jsonMap(jsonDecode(text));
        } catch (_) {
          return null;
        }
      }
    }
    if (ksPlay == null) return null;
    final adaptations = jsonFieldList(ksPlay, 'adaptationSet');
    if (adaptations == null || adaptations.isEmpty) return null;
    final representations = jsonFieldList(
      jsonMap(adaptations.first),
      'representation',
    );
    if (representations == null) return null;
    final urls = <String>[];
    for (final item in representations) {
      final url = jsonField(jsonMap(item), 'url');
      if (url.isNotEmpty) urls.add(url);
    }
    if (urls.isEmpty) return null;
    return urls.length > 3 ? urls[3] : urls.first;
  }

  int _parseCreateTime(String value) {
    if (value.isEmpty) return 0;
    if (RegExp(r'^\d+$').hasMatch(value)) {
      final number = int.tryParse(value) ?? 0;
      return number > 1000000000000 ? number ~/ 1000 : number;
    }
    final parts = value.split('-');
    if (parts.length >= 3) {
      final year = int.tryParse(parts[0]) ?? 0;
      final month = int.tryParse(parts[1]) ?? 0;
      final day = int.tryParse(parts[2]) ?? 0;
      if (year > 0 && month > 0 && day > 0) {
        return DateTime(year, month, day).millisecondsSinceEpoch ~/ 1000;
      }
    }
    final parsed = DateTime.tryParse(value);
    return parsed == null ? 0 : parsed.millisecondsSinceEpoch ~/ 1000;
  }
}
