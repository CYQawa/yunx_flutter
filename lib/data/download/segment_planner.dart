/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'download_manifest.dart';

abstract final class SegmentPlanner {
  static const maxConnections = 32;
  static const minChunk = 1024 * 1024;
  static const maxChunk = 8 * 1024 * 1024;
  static const align = 256 * 1024;
  static const elasticMin = 64 * 1024;
  static const elasticMax = 4 * 1024 * 1024;
  static const elasticAlign = 64 * 1024;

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

  /// 70% 主分片池，其余为按连接速度动态分配的弹性尾部。
  static DownloadPlan planAdaptive(int total, {required int connections}) {
    if (total <= 0) {
      return const DownloadPlan(segments: [], mainEnd: 0, connections: 1);
    }
    final workers = connections.clamp(1, maxConnections).toInt();
    final mainTarget = (total * 0.7).floor();
    final targetCount = (workers * 8).clamp(1, 512).toInt();
    var chunk = (mainTarget / targetCount).ceil();
    chunk = (chunk / align).ceil() * align;
    chunk = chunk.clamp(256 * 1024, 4 * 1024 * 1024).toInt();
    final segments = <DownloadSegment>[];
    var start = 0;
    var index = 0;
    while (start < mainTarget && start < total) {
      final end = (start + chunk - 1).clamp(start, total - 1).toInt();
      segments.add(DownloadSegment(index: index++, start: start, end: end));
      start = end + 1;
    }
    if (segments.isEmpty) {
      segments.add(DownloadSegment(index: 0, start: 0, end: total - 1));
      start = total;
    }
    return DownloadPlan(
      segments: segments,
      mainEnd: start.clamp(0, total).toInt(),
      connections: workers,
    );
  }
}

/// 主分片池 + 弹性尾部。
class DownloadPlan {
  const DownloadPlan({
    required this.segments,
    required this.mainEnd,
    required this.connections,
  });

  final List<DownloadSegment> segments;
  final int mainEnd;
  final int connections;
}

/// 动态分片分配器：只在主池耗尽后使用，按当前总速度估算每个连接约 5 秒的块。
class DynamicChunkAllocator {
  DynamicChunkAllocator({
    required this.totalSize,
    required this.connections,
    required int startOffset,
    required int startIndex,
  }) : _nextOffset = startOffset,
       _nextIndex = startIndex;

  final int totalSize;
  final int connections;
  int _nextOffset;
  int _nextIndex;

  bool get hasRemaining => _nextOffset < totalSize;

  DownloadSegment? take({
    required double bytesPerSecond,
    required int activeWorkers,
  }) {
    if (!hasRemaining) return null;
    final workers = activeWorkers.clamp(1, connections);
    var size = (bytesPerSecond / workers * 5).round();
    size = size
        .clamp(SegmentPlanner.elasticMin, SegmentPlanner.elasticMax)
        .toInt();
    final fair = ((totalSize - _nextOffset) / workers).ceil();
    if (fair < size) size = fair;
    size = (size ~/ SegmentPlanner.elasticAlign) * SegmentPlanner.elasticAlign;
    if (size < SegmentPlanner.elasticMin) size = SegmentPlanner.elasticMin;
    final start = _nextOffset;
    final end = (start + size - 1).clamp(start, totalSize - 1).toInt();
    _nextOffset = end + 1;
    return DownloadSegment(index: _nextIndex++, start: start, end: end);
  }
}
