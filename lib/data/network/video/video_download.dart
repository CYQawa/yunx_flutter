/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../../download/download_models.dart';
import '../../download/download_path_policy.dart';
import 'video_models.dart';
import 'video_naming.dart';

/// 把一条视频解析结果里的媒体转成下载任务。
///
/// 视频平台共用 `video` 下载平台（原版也只加了一个 `DownloadPlatform.VIDEO`），
/// 线程数等设置与平台内各站共享。批量下载时给文件名加「作品标题/」前缀，
/// 下载页会把它收纳成一个文件夹组。
DownloadRequest buildVideoDownloadRequest({
  required VideoParseResult result,
  required VideoMedia media,
  bool batch = false,
  String? fileName,
  String? folderName,
}) {
  final rawName = fileName?.trim().isNotEmpty == true
      ? fileName!.trim()
      : media.fileName.trim();
  final fallback = _fallbackFileName(result, media);
  var name = rawName.isEmpty ? fallback : rawName;
  name = DownloadPathPolicy.sanitizeName(name, fallback: fallback);

  if (batch && result.medias.length > 1) {
    final folder =
        folderName ??
        videoFileBase(
          result.title.isNotEmpty ? result.title : result.text,
          result.platform.displayName,
        );
    if (folder.isNotEmpty) {
      name = '$folder/$name';
    }
  }

  return DownloadRequest(
    url: media.url,
    fileName: name,
    headers: media.headers,
    platform: 'video',
    isHls: media.isHls,
    totalSize: media.size > 0 ? media.size : 0,
  );
}

/// 批量下载全部媒体（顺序与原解析结果一致）。
List<DownloadRequest> buildVideoDownloadRequests(VideoParseResult result) {
  // 文件夹只算一次：没有标题的微博图集也不能因为逐条取时间而拆成多个文件夹。
  final folder = videoFileBase(
    result.title.isNotEmpty ? result.title : result.text,
    result.platform.displayName,
  );
  return [
    for (final media in result.medias)
      buildVideoDownloadRequest(
        result: result,
        media: media,
        batch: true,
        folderName: folder,
      ),
  ];
}

String _fallbackFileName(VideoParseResult result, VideoMedia media) {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final base = videoFileBase(
    result.title,
    '${result.platform.displayName}_$stamp',
  );
  return switch (media.kind) {
    VideoMediaKind.video => '$base.mp4',
    VideoMediaKind.audio => '$base.m4a',
    VideoMediaKind.image => '${base}_1.jpg',
  };
}
