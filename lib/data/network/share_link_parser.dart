/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'share_platform.dart';

/// 解析结果：平台 + shareId + 提取码。
class ParsedShare {
  const ParsedShare({
    required this.shareId,
    required this.platform,
    this.pwd,
  });

  final String shareId;
  final SharePlatform platform;
  final String? pwd;

  @override
  String toString() =>
      'ParsedShare(${platform.name}, $shareId, pwd: $pwd)';
}

/// 从分享链接或整段分享文案里提取 shareId 与提取码。
abstract final class ShareLinkParser {
  static final RegExp _urlRegex = RegExp(r'https?://[^\s]+');

  static final RegExp _quarkRegex = _ci(r'pan\.quark\.cn/s/([A-Za-z0-9]+)');
  static final RegExp _ucRegex = _ci(r'drive\.uc\.cn/s/([A-Za-z0-9]+)');
  static final RegExp _xunleiRegex = _ci(r'pan\.xunlei\.com/s/([A-Za-z0-9_-]+)');
  static final RegExp _baiduRegex = _ci(r'pan\.baidu\.com/s/(1[A-Za-z0-9_-]+)');
  static final RegExp _c139Regex = _ci(r'yun\.139\.com/shareweb/.*?/w/i/([A-Za-z0-9_-]+)');

  // 123 云盘三种形态：www.123pan.com/s/<key>、<uid>.share.123pan.cn/123pan/<key>、
  // api/srr?sk=<key>&st=s。ShareKey 含一个中划线。
  static final RegExp _pan123Regex = _ci(r'123(?:865|pan)\.(?:com|cn)/s/([A-Za-z0-9]+-[A-Za-z0-9]+)');
  static final RegExp _pan123SubRegex = _ci(r'share\.123pan\.cn/123pan/([A-Za-z0-9-]+)');
  static final RegExp _pan123SrrRegex = _ci(r'api/srr\?sk=([A-Za-z0-9-]+)');

  // 115：/s/<share_code>（11 位 sw 开头），另有口令形态 /<code>-<提取码>/
  static final RegExp _pan115Regex = _ci(r'115(?:cdn|rc)?\.com/s/(sw[A-Za-z0-9]+)');
  static final RegExp _pan115CommandRegex = _ci(r'115(?:cdn|rc)?\.com/(sw[A-Za-z0-9]{8,})-([A-Za-z0-9]{4,8})');
  static final RegExp _pwdIn115UrlRegex = RegExp(r'[?&]password=([A-Za-z0-9]+)');

  static final RegExp _guangyaRegex = _ci(r'guangyapan\.com/s/([A-Za-z0-9_-]+)');

  // 蓝奏云优享版：ilanzou 域名，路径 /s/<id>。必须先于蓝奏云判断。
  static final RegExp _ilanzouRegex =
      _ci(r'(?:^|[/.])ilanzou\.(?:com|net|org|cn)/s/([A-Za-z0-9_-]+)');

  // 蓝奏云域名族：lanzou*、lan[zs]o[ux]、lanzn。前置边界用于带子域的域名，
  // 否则 www.ilanzou.com 里的 lanzou.com 会被误判成蓝奏云。
  static final RegExp _lanzouRegex =
      _ci(r'(?:^|[/.])(?:lanzou[a-z0-9-]*|lan[zs]o[ux]|lanzn)\.(?:com|net|org|cn)/([A-Za-z0-9]+)');

  static final RegExp _pwdInLanzouUrlRegex =
      _ci(r'[?&](?:pwd|pass|passcode|password)=([A-Za-z0-9]+)');
  static final RegExp _pwdInUrlRegex = RegExp(r'[?&]pwd=([A-Za-z0-9]+)');
  static final RegExp _pwdInTextRegex = RegExp(r'(?:提取码|访问码|密码)[：:]\s*([A-Za-z0-9]{4,8})');

  static RegExp _ci(String pattern) =>
      RegExp(pattern, caseSensitive: false);

  /// 去掉链接末尾的中英文标点
  static String _trimTrailing(String value) {
    const trailing = '。，,；;)]}"\'';
    var end = value.length;
    while (end > 0 && trailing.contains(value[end - 1])) {
      end--;
    }
    return value.substring(0, end);
  }

  static String? _pwdFrom(String url, String text, RegExp urlPattern) {
    return urlPattern.firstMatch(url)?.group(1) ??
        _pwdInTextRegex.firstMatch(text)?.group(1);
  }

  static ParsedShare? parse(String text) {
    final rawUrl = _urlRegex.firstMatch(text.trim())?.group(0);
    if (rawUrl == null) return null;
    final url = _trimTrailing(rawUrl);

    String? id(RegExp pattern) => pattern.firstMatch(url)?.group(1);

    final quarkId = id(_quarkRegex);
    if (quarkId != null) {
      return ParsedShare(
        shareId: quarkId,
        platform: SharePlatform.quark,
        pwd: _pwdFrom(url, text, _pwdInUrlRegex),
      );
    }

    final ucId = id(_ucRegex);
    if (ucId != null) {
      return ParsedShare(
        shareId: ucId,
        platform: SharePlatform.uc,
        pwd: _pwdFrom(url, text, _pwdInUrlRegex),
      );
    }

    final xunleiId = id(_xunleiRegex);
    if (xunleiId != null) {
      return ParsedShare(
        shareId: xunleiId,
        platform: SharePlatform.xunlei,
        pwd: _pwdFrom(url, text, _pwdInUrlRegex),
      );
    }

    // 百度 surl 不含开头的 1（verify/list 接口用 1 后面的部分）
    final baiduId = id(_baiduRegex);
    if (baiduId != null) {
      return ParsedShare(
        shareId: baiduId.substring(1),
        platform: SharePlatform.baidu,
        pwd: _pwdFrom(url, text, _pwdInUrlRegex),
      );
    }

    final c139Id = id(_c139Regex);
    if (c139Id != null) {
      return ParsedShare(
        shareId: c139Id,
        platform: SharePlatform.c139,
        pwd: _pwdFrom(url, text, _pwdInUrlRegex),
      );
    }

    for (final pattern in [_pan123Regex, _pan123SubRegex, _pan123SrrRegex]) {
      final shareId = id(pattern);
      if (shareId != null) {
        return ParsedShare(
          shareId: shareId,
          platform: SharePlatform.pan123,
          pwd: _pwdFrom(url, text, _pwdInUrlRegex),
        );
      }
    }

    final pan115Id = id(_pan115Regex);
    if (pan115Id != null) {
      return ParsedShare(
        shareId: pan115Id,
        platform: SharePlatform.pan115,
        pwd: _pwdFrom(url, text, _pwdIn115UrlRegex),
      );
    }

    // 115 口令形态：/<share_code>-<提取码>/
    final command = _pan115CommandRegex.firstMatch(url);
    if (command != null) {
      return ParsedShare(
        shareId: command.group(1)!,
        platform: SharePlatform.pan115,
        pwd: command.group(2),
      );
    }

    final guangyaId = id(_guangyaRegex);
    if (guangyaId != null) {
      return ParsedShare(
        shareId: guangyaId,
        platform: SharePlatform.guangya,
        pwd: _pwdFrom(url, text, _pwdInUrlRegex),
      );
    }

    final ilanzouId = id(_ilanzouRegex);
    if (ilanzouId != null) {
      return ParsedShare(
        shareId: ilanzouId,
        platform: SharePlatform.ilanzou,
        pwd: _pwdFrom(url, text, _pwdInLanzouUrlRegex),
      );
    }

    final lanzouId = id(_lanzouRegex);
    if (lanzouId != null) {
      return ParsedShare(
        shareId: lanzouId,
        platform: SharePlatform.lanzou,
        pwd: _pwdFrom(url, text, _pwdInLanzouUrlRegex),
      );
    }

    return null;
  }
}
