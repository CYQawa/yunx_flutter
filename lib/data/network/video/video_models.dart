/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'video_platform.dart';

/// 媒体类型：视频（mp4 / m3u8）、图片（图集）、音频。
enum VideoMediaKind { video, image, audio }

/// 一条可下载的媒体。
///
/// 与网盘的 `DownloadLink` 不同，视频直链通常要求各自的 `Referer` / `User-Agent` /
/// `Cookie`，所以请求头跟随媒体一起保存，下载时原样使用。
class VideoMedia {
  const VideoMedia({
    required this.url,
    required this.kind,
    this.fileName = '',
    this.size = -1,
    this.isHls = false,
    this.headers = const {},
    this.quality = '',
    this.audioUrl = '',
    this.audioHeaders = const {},
    this.motionUrl = '',
  });

  final String url;
  final VideoMediaKind kind;
  final String fileName;

  /// 字节数；-1 表示解析时未知。
  final int size;

  /// m3u8 流，下载时走 HLS 路径（AcFun）。
  final bool isHls;

  final Map<String, String> headers;

  /// 清晰度 / 规格标签，仅用于界面展示。
  final String quality;

  /// 需要合轨的音轨地址；Flutter 下载链路暂不支持合轨，保留字段便于后续接入。
  final String audioUrl;
  final Map<String, String> audioHeaders;

  /// 动图资源（Live Photo），当前仅保存解析结果，下载时暂按静图处理。
  final String motionUrl;

  VideoMedia copyWith({
    String? url,
    VideoMediaKind? kind,
    String? fileName,
    int? size,
    bool? isHls,
    Map<String, String>? headers,
    String? quality,
    String? audioUrl,
    Map<String, String>? audioHeaders,
    String? motionUrl,
  }) {
    return VideoMedia(
      url: url ?? this.url,
      kind: kind ?? this.kind,
      fileName: fileName ?? this.fileName,
      size: size ?? this.size,
      isHls: isHls ?? this.isHls,
      headers: headers ?? this.headers,
      quality: quality ?? this.quality,
      audioUrl: audioUrl ?? this.audioUrl,
      audioHeaders: audioHeaders ?? this.audioHeaders,
      motionUrl: motionUrl ?? this.motionUrl,
    );
  }
}

/// 一次视频解析的结果（一个作品）。
class VideoParseResult {
  const VideoParseResult({
    required this.platform,
    required this.title,
    this.author = '',
    this.authorId = '',
    this.avatar = '',
    this.cover = '',
    this.text = '',
    this.timestampSeconds = 0,
    this.url = '',
    this.medias = const [],
    this.notice = '',
  });

  final VideoPlatform platform;
  final String title;
  final String author;

  /// 作者在该平台的 ID，仅用于界面展示与详细命名。
  final String authorId;

  final String avatar;
  final String cover;

  /// 正文 / 文案原文。
  final String text;

  /// 发布时间戳（秒），0 表示未知。
  final int timestampSeconds;

  /// 作品原始网页地址。
  final String url;

  final List<VideoMedia> medias;

  /// 非致命提示（例如小红书图片回退到带水印地址）。
  final String notice;

  int get videoCount =>
      medias.where((media) => media.kind == VideoMediaKind.video).length;

  int get imageCount =>
      medias.where((media) => media.kind == VideoMediaKind.image).length;

  int get audioCount =>
      medias.where((media) => media.kind == VideoMediaKind.audio).length;

  /// 结果页与解析历史共用的标题回退：无标题时取正文首行。
  String get displayTitle {
    if (title.trim().isNotEmpty) return title.trim();
    final body = text.trim();
    if (body.isEmpty) return '无标题作品';
    final firstLine = body.split('\n').first.trim();
    return firstLine.isEmpty ? '无标题作品' : firstLine;
  }

  VideoParseResult copyWith({
    String? title,
    String? author,
    String? authorId,
    String? avatar,
    String? cover,
    String? text,
    int? timestampSeconds,
    String? url,
    List<VideoMedia>? medias,
    String? notice,
  }) {
    return VideoParseResult(
      platform: platform,
      title: title ?? this.title,
      author: author ?? this.author,
      authorId: authorId ?? this.authorId,
      avatar: avatar ?? this.avatar,
      cover: cover ?? this.cover,
      text: text ?? this.text,
      timestampSeconds: timestampSeconds ?? this.timestampSeconds,
      url: url ?? this.url,
      medias: medias ?? this.medias,
      notice: notice ?? this.notice,
    );
  }
}

/// 解析失败分类，决定给用户看什么提示。
enum VideoParseErrorKind { blocked, notFound, network, unsupported, unknown }

/// 视频解析异常。
class VideoParseException implements Exception {
  const VideoParseException(this.kind, this.message, {this.cause});

  final VideoParseErrorKind kind;
  final String message;
  final Object? cause;

  /// 面向用户的一句话提示。
  String get userMessage {
    if (message.trim().isNotEmpty) return message;
    return switch (kind) {
      VideoParseErrorKind.blocked => '平台风控拦截了本次请求，请稍后重试',
      VideoParseErrorKind.notFound => '内容不存在、已删除或不可见',
      VideoParseErrorKind.network => '网络请求失败，请检查网络后重试',
      VideoParseErrorKind.unsupported => '暂不支持该链接',
      VideoParseErrorKind.unknown => '解析失败，请稍后重试',
    };
  }

  @override
  String toString() => 'VideoParseException(${kind.name}): $message';
}
