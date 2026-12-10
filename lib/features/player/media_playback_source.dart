/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../../data/network/video/video_http.dart';

/// 播放器要展示的媒体类型。
enum MediaPlaybackKind { video, audio }

/// 一次在线播放需要的全部信息。
///
/// 直链通常校验 `Referer` / `User-Agent` / `Cookie`，所以请求头必须和下载链路
/// 使用同一份，不能只传一个 URL。
class MediaPlaybackSource {
  const MediaPlaybackSource({
    required this.url,
    required this.kind,
    this.title = '',
    this.subtitle = '',
    this.artworkUrl = '',
    this.artworkHeaders = const {},
    this.headers = const {},
    this.isHls = false,
  });

  final String url;
  final MediaPlaybackKind kind;

  /// 页面标题；为空时由调用方决定回退文案。
  final String title;

  /// 清晰度、文件大小等副标题。
  final String subtitle;

  /// 音频封面或视频海报；为空时用占位图。
  final String artworkUrl;
  final Map<String, String> artworkHeaders;

  /// 播放请求头，不能包含空值。
  final Map<String, String> headers;

  /// 地址是 HLS，但可能不带 `.m3u8` 后缀。
  final bool isHls;

  bool get hasUrl => url.trim().isNotEmpty;
  bool get isVideo => kind == MediaPlaybackKind.video;
  bool get isAudio => kind == MediaPlaybackKind.audio;
}

/// 播放请求头归一化：去空值，并在缺少 UA 时补桌面 Chrome UA。
///
/// 与 Kotlin 原版 `httpDataSourceFactory` 的规则一致。返回的是新 Map，
/// 调用方传入的请求头不会被修改。
Map<String, String> normalizeMediaHeaders(Map<String, String> headers) {
  final normalized = <String, String>{};
  var hasUserAgent = false;
  for (final entry in headers.entries) {
    final key = entry.key.trim();
    if (key.isEmpty || entry.value.trim().isEmpty) continue;
    normalized[key] = entry.value;
    if (key.toLowerCase() == 'user-agent') hasUserAgent = true;
  }
  if (!hasUserAgent) {
    normalized['User-Agent'] = VideoHttp.uaChrome;
  }
  return Map<String, String>.unmodifiable(normalized);
}

/// 时长显示：不足一小时用 `m:ss`，否则 `h:mm:ss`。
String formatPlaybackDuration(Duration? value) {
  final duration = value ?? Duration.zero;
  final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final seconds = totalSeconds % 60;
  final minutes = totalSeconds ~/ 60;
  final hours = minutes ~/ 60;
  final minutePart = minutes % 60;
  final secondPart = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${minutePart.toString().padLeft(2, '0')}:$secondPart';
  }
  return '$minutes:$secondPart';
}

/// 把 libmpv 的错误翻译成面向用户的一句话。
///
/// 原始错误可能带完整直链或请求信息，不能原样展示给用户。
String mediaPlaybackErrorMessage(String? raw) {
  final text = (raw ?? '').toLowerCase();
  if (text.isEmpty) return '播放失败，请稍后重试';
  if (text.contains('403') ||
      text.contains('401') ||
      text.contains('forbidden') ||
      text.contains('unauthorized')) {
    return '平台拒绝了播放请求，直链可能已过期，请重新解析后再试';
  }
  if (text.contains('404') || text.contains('not found')) {
    return '视频不存在或直链已失效，请重新解析后再试';
  }
  if (text.contains('codec') ||
      text.contains('format') ||
      text.contains('unsupported')) {
    return '当前格式或编码暂不支持播放';
  }
  return '播放失败，直链可能已过期或格式不受支持';
}

/// 写日志前去掉 URL，避免把带签名的直链写进日志。
String sanitizePlaybackError(String raw) {
  final withoutUrls = raw.replaceAll(RegExp(r'https?://\S+'), '<url>');
  return withoutUrls.length <= 240
      ? withoutUrls
      : '${withoutUrls.substring(0, 240)}…';
}
