/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'video_platform.dart';

/// 识别结果：一条链接属于哪个平台、是哪种资源。
///
/// [kind] 使用平台自己的词（video / note / photo / status / fid / tv / ac / artwork / short），
/// [isShortLink] 为 true 时 [id] 为空，需要先跟随重定向。
class DetectedVideoLink {
  const DetectedVideoLink({
    required this.platform,
    required this.kind,
    required this.id,
    required this.url,
    this.isShortLink = false,
  });

  final VideoPlatform platform;
  final String kind;
  final String id;
  final String url;
  final bool isShortLink;

  DetectedVideoLink copyWith({
    VideoPlatform? platform,
    String? kind,
    String? id,
    String? url,
    bool? isShortLink,
  }) {
    return DetectedVideoLink(
      platform: platform ?? this.platform,
      kind: kind ?? this.kind,
      id: id ?? this.id,
      url: url ?? this.url,
      isShortLink: isShortLink ?? this.isShortLink,
    );
  }

  @override
  String toString() =>
      'DetectedVideoLink(${platform.id}, $kind, $id, short: $isShortLink)';
}

/// 从用户粘贴的任意文本里识别视频平台链接。
///
/// 识别规则逐条照搬 Kotlin 原版 `VideoLinkParser`：只认链接，不支持裸数字 ID，
/// 顺序即优先级（短链优先于长链）。识别不到的文本返回 null，由解析页回落到网盘解析。
abstract final class VideoLinkParser {
  static final RegExp _urlRegex = RegExp(r'https?://[^\s]+');

  static const String _trailing = '。，,；;)]}"\'、！？…';

  static final List<_VideoLinkRule> _rules = [
    // ---------- 抖音 ----------
    _VideoLinkRule(
      VideoPlatform.douyin,
      'short',
      RegExp(r'v\.douyin\.com/[A-Za-z0-9_\-]+', caseSensitive: false),
    ),
    _VideoLinkRule(
      VideoPlatform.douyin,
      'short',
      RegExp(r'jx\.douyin\.com/[A-Za-z0-9_\-]+', caseSensitive: false),
    ),
    _VideoLinkRule(
      VideoPlatform.douyin,
      'video',
      RegExp(
        r'(?:www\.)?douyin\.com/(video|note)/(\d{10,})',
        caseSensitive: false,
      ),
    ),
    _VideoLinkRule(
      VideoPlatform.douyin,
      'video',
      RegExp(r'douyin\.com/[^\s]*[?&]modal_id=(\d{10,})', caseSensitive: false),
    ),
    _VideoLinkRule(
      VideoPlatform.douyin,
      'video',
      RegExp(
        r'iesdouyin\.com/share/(?:slides|video|note)/(\d{10,})',
        caseSensitive: false,
      ),
    ),
    _VideoLinkRule(
      VideoPlatform.douyin,
      'video',
      RegExp(
        r'm\.douyin\.com/share/(?:slides|video|note)/(\d{10,})',
        caseSensitive: false,
      ),
    ),
    _VideoLinkRule(
      VideoPlatform.douyin,
      'video',
      RegExp(
        r'jingxuan\.douyin\.com/m/(?:slides|video|note)/(\d{10,})',
        caseSensitive: false,
      ),
    ),

    // ---------- 小红书 ----------
    _VideoLinkRule(
      VideoPlatform.xhs,
      'short',
      RegExp(
        r'xhslink\.(?:com|cn)/[A-Za-z0-9._?%&+=/#@\-]+',
        caseSensitive: false,
      ),
    ),
    _VideoLinkRule(
      VideoPlatform.xhs,
      'note',
      RegExp(
        r'xiaohongshu\.com/(?:explore|discovery/item|discovery)/([0-9a-zA-Z]{10,})',
        caseSensitive: false,
      ),
    ),

    // ---------- 快手 ----------
    _VideoLinkRule(
      VideoPlatform.kuaishou,
      'short',
      RegExp(r'v\.kuaishou\.com/[A-Za-z\d._?%&+\-=/#]+', caseSensitive: false),
    ),
    _VideoLinkRule(
      VideoPlatform.kuaishou,
      'photo',
      RegExp(
        r'(?:www\.)?kuaishou\.com/(?:short-video|fw/photo|fw/long-video)/([A-Za-z\d]+)',
        caseSensitive: false,
      ),
    ),
    _VideoLinkRule(
      VideoPlatform.kuaishou,
      'photo',
      RegExp(r'(?:www\.)?kuaishou\.com/f/([A-Za-z\d]+)', caseSensitive: false),
    ),
    _VideoLinkRule(
      VideoPlatform.kuaishou,
      'photo',
      RegExp(
        r'(?:v\.m\.)?chenzhongtech\.com/fw/(?:photo|long-video)/([A-Za-z\d]+)',
        caseSensitive: false,
      ),
    ),

    // ---------- 微博 ----------
    _VideoLinkRule(
      VideoPlatform.weibo,
      'tv',
      RegExp(r'weibo\.com/tv/show/\d{4}:\d+\?mid=(\d+)', caseSensitive: false),
    ),
    _VideoLinkRule(
      VideoPlatform.weibo,
      'fid',
      RegExp(r'video\.weibo\.com/show\?fid=(\d+:\d+)', caseSensitive: false),
    ),
    _VideoLinkRule(
      VideoPlatform.weibo,
      'status',
      RegExp(
        r'weibo\.cn/(?:status|statuses|detail)/([0-9a-zA-Z]+)',
        caseSensitive: false,
      ),
    ),
    _VideoLinkRule(
      VideoPlatform.weibo,
      'status',
      RegExp(r'weibo\.com/\d+/([0-9a-zA-Z]{6,})', caseSensitive: false),
    ),

    // ---------- AcFun ----------
    _VideoLinkRule(
      VideoPlatform.acfun,
      'ac',
      RegExp(r'acfun\.cn/.*(?:ac=|/ac)(\d+)', caseSensitive: false),
    ),

    // ---------- 哔哩哔哩 ----------
    _VideoLinkRule(
      VideoPlatform.bilibili,
      'short',
      RegExp(r'b23\.tv/[A-Za-z\d]+', caseSensitive: false),
    ),
    _VideoLinkRule(
      VideoPlatform.bilibili,
      'short',
      RegExp(r'bili2233\.cn/[A-Za-z\d]+', caseSensitive: false),
    ),
    _VideoLinkRule(
      VideoPlatform.bilibili,
      'video',
      RegExp(
        r'bilibili\.com/video/(BV[0-9a-zA-Z]{10}|av\d+)',
        caseSensitive: false,
      ),
    ),

    // ---------- Pixiv ----------
    _VideoLinkRule(
      VideoPlatform.pixiv,
      'artwork',
      RegExp(r'pixiv\.net/(?:[a-z]{2}/)?artworks/(\d+)', caseSensitive: false),
    ),
    _VideoLinkRule(
      VideoPlatform.pixiv,
      'artwork',
      RegExp(
        r'pixiv\.net/member_illust\.php\?[^\s]*illust_id=(\d+)',
        caseSensitive: false,
      ),
    ),
  ];

  /// 去掉链接末尾的中英文标点。
  static String _trimTrailing(String value) {
    var end = value.length;
    while (end > 0 && _trailing.contains(value[end - 1])) {
      end--;
    }
    return value.substring(0, end);
  }

  static DetectedVideoLink? parse(String text) {
    final rawUrl = _urlRegex.firstMatch(text.trim())?.group(0);
    if (rawUrl == null) return null;
    final url = _trimTrailing(rawUrl);
    if (url.isEmpty) return null;
    for (final rule in _rules) {
      final match = rule.regex.firstMatch(url);
      if (match == null) continue;
      var id = '';
      for (var i = match.groupCount; i >= 1; i--) {
        final candidate = match.group(i)?.trim() ?? '';
        if (candidate.isNotEmpty) {
          id = candidate;
          break;
        }
      }
      final isShort = rule.kind == 'short';
      return DetectedVideoLink(
        platform: rule.platform,
        kind: rule.kind,
        id: isShort ? '' : id,
        url: url.startsWith('http') ? url : 'https://$url',
        isShortLink: isShort,
      );
    }
    return null;
  }

  /// 剪贴板建议用：这段文本里有没有可解析的视频链接。
  static bool looksLikeVideoLink(String text) => parse(text) != null;
}

class _VideoLinkRule {
  const _VideoLinkRule(this.platform, this.kind, this.regex);

  final VideoPlatform platform;
  final String kind;
  final RegExp regex;
}
