/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'download_manifest.dart';

abstract final class SegmentPlanner {
  static const maxConnections = 8;
  static const minChunk = 1024 * 1024;
  static const maxChunk = 8 * 1024 * 1024;
  static const align = 256 * 1024;

  static int connectionsFor(int total) {
    if (total <= 0) return 1;
    return (total / (4 * 1024 * 1024)).ceil().clamp(1, maxConnections).toInt();
  }

  static int chunkSizeFor(int total, int connections) {
    final target = total ~/ (connections * 16);
    final clamped = target.clamp(minChunk, maxChunk).toInt();
    return (clamped ~/ align) * align;
  }

  static List<DownloadSegment> plan(int total, {int? connections}) {
    if (total <= 0) return [];
    final workers = connectionsFor(total);
    final workersUsed = (connections ?? workers)
        .clamp(1, maxConnections)
        .toInt();
    final size = chunkSizeFor(total, workersUsed);
    final segments = <DownloadSegment>[];
    var start = 0;
    var index = 0;
    while (start < total) {
      final end = (start + size - 1).clamp(start, total - 1).toInt();
      segments.add(DownloadSegment(index: index++, start: start, end: end));
      start = end + 1;
    }
    return segments;
  }
}
