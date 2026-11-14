/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 蓝奏云域名判定。
///
/// 与 [ShareLinkParser] 里的蓝奏域名族必须保持一致：
/// 那边负责从链接里抠 shareId，这边负责判断「这个 host 是不是蓝奏」。
/// 两边漂移就会出现「认得出链接、却判不是蓝奏」的怪事。
abstract final class LanzouConstants {
  static final RegExp _hostRegex = RegExp(
    r'^(?:[a-z0-9-]+\.)*(?:lanzou[a-z]?|lan[zs]o[ux]|lanzn)\.(?:com|net|org|cn)$',
    caseSensitive: false,
  );

  static bool isLanzouHost(String host) => _hostRegex.hasMatch(host);
}
