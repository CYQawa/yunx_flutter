/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class DownloadSegment {
  DownloadSegment({
    required this.index,
    required this.start,
    required this.end,
    this.received = 0,
    this.persistedReceived = 0,
    this.complete = false,
    this.preemptCount = 0,
  });

  final int index;
  final int start;

  /// 慢分片被抢占时会缩短到已写入的末尾，剩余区间作为新分片追加。
  int end;
  int received;

  /// 已经 flush 到文件、可以安全写入 manifest 的字节数。
  int persistedReceived;
  bool complete;
  int preemptCount;

  /// 运行期标记，不写入 manifest；防止队列游标重复领取已分配尾部。
  bool assigned = false;

  int get length => end - start + 1;

  Map<String, Object?> toJson() => {
    'index': index,
    'start': start,
    'end': end,
    'received': persistedReceived,
    'complete': complete,
    'preemptCount': preemptCount,
  };

  factory DownloadSegment.fromJson(Map<String, Object?> json) {
    final start = (json['start'] as num?)?.toInt() ?? 0;
    final end = (json['end'] as num?)?.toInt() ?? -1;
    final received = (json['received'] as num?)?.toInt() ?? 0;
    return DownloadSegment(
      index: (json['index'] as num?)?.toInt() ?? 0,
      start: start,
      end: end,
      received: received.clamp(0, (end - start + 1).clamp(0, 1 << 62)).toInt(),
      persistedReceived: received
          .clamp(0, (end - start + 1).clamp(0, 1 << 62))
          .toInt(),
      complete: json['complete'] == true,
      preemptCount: (json['preemptCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 一个任务的断点信息。写入 `workDir/manifest.json`。
class DownloadManifest {
  DownloadManifest({
    required this.totalSize,
    required this.etag,
    required this.lastModified,
    required this.segments,
    int? allocatedEnd,
  }) : allocatedEnd =
           allocatedEnd ??
           (segments.isEmpty
               ? 0
               : segments
                     .map((segment) => segment.end + 1)
                     .reduce((a, b) => a > b ? a : b));

  final int totalSize;
  final String etag;
  final String lastModified;
  final List<DownloadSegment> segments;

  /// 已经规划到的绝对字节位置；之后属于尚未分配的弹性尾部。
  int allocatedEnd;

  static const version = 2;

  int get downloadedBytes =>
      segments.fold(0, (sum, segment) => sum + segment.received);

  bool get complete =>
      allocatedEnd >= totalSize &&
      segments.isNotEmpty &&
      segments.every((segment) => segment.complete);

  Map<String, Object?> toJson() => {
    'version': version,
    'totalSize': totalSize,
    'etag': etag,
    'lastModified': lastModified,
    'allocatedEnd': allocatedEnd,
    'segments': segments.map((e) => e.toJson()).toList(),
  };

  factory DownloadManifest.fromJson(Map<String, Object?> json) {
    final rawSegments = (json['segments'] as List?) ?? const [];
    final segments =
        rawSegments
            .whereType<Map>()
            .map((e) => DownloadSegment.fromJson(e.cast<String, Object?>()))
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    return DownloadManifest(
      totalSize: (json['totalSize'] as num?)?.toInt() ?? 0,
      etag: json['etag'] as String? ?? '',
      lastModified: json['lastModified'] as String? ?? '',
      segments: segments,
      allocatedEnd: (json['allocatedEnd'] as num?)?.toInt(),
    );
  }

  bool validFor(int total, String newEtag, String newLastModified) {
    if (totalSize != total || segments.isEmpty) return false;
    if (etag.isNotEmpty && newEtag.isNotEmpty && etag != newEtag) return false;
    if (lastModified.isNotEmpty &&
        newLastModified.isNotEmpty &&
        lastModified != newLastModified) {
      return false;
    }
    var expected = 0;
    for (final segment in segments) {
      if (segment.start != expected || segment.end < segment.start) {
        return false;
      }
      expected = segment.end + 1;
    }
    return expected == totalSize || expected == allocatedEnd;
  }
}

class DownloadManifestStore {
  DownloadManifestStore(this.workDir);

  final String workDir;

  String get partPath => p.join(workDir, 'data.part');
  String get manifestPath => p.join(workDir, 'manifest.json');

  File get partFile => File(partPath);

  Future<DownloadManifest?> load() async {
    final file = File(manifestPath);
    if (!await file.exists()) return null;
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) return null;
      final manifest = DownloadManifest.fromJson(raw.cast<String, Object?>());
      if (manifest.segments.isEmpty) return null;
      return manifest;
    } catch (_) {
      return null;
    }
  }

  /// 先写临时文件再 rename，避免掉电留下半个 JSON。
  Future<void> save(DownloadManifest manifest) async {
    await Directory(workDir).create(recursive: true);
    final tmp = File('$manifestPath.tmp');
    await tmp.writeAsString(jsonEncode(manifest.toJson()), flush: true);
    await tmp.rename(manifestPath);
  }
}
