/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'video_link_parser.dart';
import 'video_models.dart';
import 'video_platform.dart';
import 'video_webview.dart';

/// 单个视频平台的解析器。
///
/// 实现约定（与 Kotlin 原版一致）：
/// - 网络请求走 [VideoHttp]，不要另建 Dio；
/// - 失败一律抛 [VideoParseException]；
/// - [cookie] 为该平台完整 Cookie，未登录为空串；
/// - 媒体必须携带其直链真正需要的 Referer/UA/Cookie。
abstract class VideoParser {
  VideoPlatform get platform;

  Future<VideoParseResult> parse(
    DetectedVideoLink link,
    String cookie, {
    VideoWebViewRunner? webView,
  });

  /// 保存登录态前的校验：返回昵称，无效返回 null。
  Future<String?> validateCookie(String cookie) async {
    return cookie.trim().isEmpty ? null : '';
  }
}
