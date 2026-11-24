/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'download_http.dart';
import 'download_manifest.dart';
import 'download_models.dart';
import 'segment_planner.dart';

class DownloadEngineResult {
  const DownloadEngineResult({
    required this.filePath,
    required this.rangeIgnored,
  });

  final String filePath;
  final bool rangeIgnored;
}

class _RangeIgnored implements Exception {
  const _RangeIgnored();
}

class _WriteGate {
  Future<void> _tail = Future<void>.value();

  Future<void> run(Future<void> Function() action) {
    final completer = Completer<void>();
    _tail = _tail.then((_) async {
      try {
        await action();
        completer.complete();
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }
}

class _SegmentQueue {
  _SegmentQueue(this.manifest);

  final DownloadManifest manifest;
  int _cursor = 0;

  bool get hasPending => _cursor < manifest.segments.length;

  DownloadSegment? take() {
    while (_cursor < manifest.segments.length) {
      final segment = manifest.segments[_cursor++];
      if (!segment.complete) return segment;
    }
    return null;
  }
}

class DownloadEngine {
  DownloadEngine({DownloadHttpClient? http, this.maxConnections = 8})
    : http = http ?? DownloadHttpClient();

  final DownloadHttpClient http;
  final int maxConnections;

  Future<DownloadEngineResult> download({
    required Uri url,
    required DownloadProbe probe,
    required Map<String, String> headers,
    required DownloadManifestStore store,
    required DownloadCancelToken cancelToken,
    required void Function(int downloaded, int connections) onProgress,
  }) async {
    if (!probe.supportsRange || probe.totalSize <= 0) {
      return _downloadSingle(
        url: url,
        headers: headers,
        store: store,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
    }
    try {
      return await _downloadSegmented(
        url: url,
        probe: probe,
        headers: headers,
        store: store,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
    } on _RangeIgnored {
      return _downloadSingle(
        url: url,
        headers: headers,
        store: store,
        cancelToken: cancelToken,
        onProgress: onProgress,
        forceRestart: true,
      );
    }
  }

  Future<DownloadEngineResult> _downloadSegmented({
    required Uri url,
    required DownloadProbe probe,
    required Map<String, String> headers,
    required DownloadManifestStore store,
    required DownloadCancelToken cancelToken,
    required void Function(int downloaded, int connections) onProgress,
  }) async {
    await Directory(store.workDir).create(recursive: true);
    var manifest = await store.load();
    if (manifest == null ||
        !manifest.validFor(probe.totalSize, probe.etag, probe.lastModified)) {
      manifest = DownloadManifest(
        totalSize: probe.totalSize,
        etag: probe.etag,
        lastModified: probe.lastModified,
        segments: SegmentPlanner.plan(
          probe.totalSize,
          connections: maxConnections,
        ),
      );
      if (await store.partFile.exists()) {
        await store.partFile.delete();
      }
      await store.save(manifest);
    }

    final raf = await store.partFile.open(mode: FileMode.append);
    await raf.truncate(probe.totalSize);
    final writeGate = _WriteGate();
    final queue = _SegmentQueue(manifest);
    var active = 0;
    var downloaded = manifest.segments.fold<int>(
      0,
      (sum, segment) => sum + segment.persistedReceived,
    );
    Timer? manifestTimer;
    var saving = false;

    Future<void> persist() async {
      if (saving) return;
      saving = true;
      try {
        await store.save(manifest!);
      } finally {
        saving = false;
      }
    }

    manifestTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(persist());
    });

    Object? failure;
    Future<void> worker() async {
      while (!cancelToken.isCancelled && failure == null) {
        final segment = queue.take();
        if (segment == null) break;
        active++;
        try {
          await _fetchSegment(
            url: url,
            headers: headers,
            segment: segment,
            raf: raf,
            writeGate: writeGate,
            cancelToken: cancelToken,
            onBytes: (bytes) {
              downloaded += bytes;
              onProgress(downloaded, active);
            },
            onFlushed: (persisted) {
              segment.persistedReceived = persisted;
              segment.received = persisted;
            },
          );
          onProgress(downloaded, active);
          await persist();
        } catch (error) {
          failure ??= error;
          if (error is! _RangeIgnored) cancelToken.cancel();
          break;
        } finally {
          active--;
        }
      }
    }

    try {
      final workers = math.min(
        maxConnections,
        math.max(1, SegmentPlanner.connectionsFor(probe.totalSize)),
      );
      await Future.wait(List.generate(workers, (_) => worker()));
    } finally {
      manifestTimer.cancel();
      await raf.close();
      await persist();
    }
    if (failure != null) throw failure!;
    if (cancelToken.isCancelled) {
      throw const DownloadException('已取消', cancelled: true);
    }
    if (!manifest.complete) {
      throw const DownloadException('下载未完成，可点击继续续传');
    }
    return DownloadEngineResult(filePath: store.partPath, rangeIgnored: false);
  }

  Future<void> _fetchSegment({
    required Uri url,
    required Map<String, String> headers,
    required DownloadSegment segment,
    required RandomAccessFile raf,
    required _WriteGate writeGate,
    required DownloadCancelToken cancelToken,
    required void Function(int bytes) onBytes,
    required void Function(int persisted) onFlushed,
  }) async {
    var attempt = 0;
    while (!segment.complete) {
      cancelToken.throwIfCancelled();
      final start = segment.start + segment.received;
      if (start > segment.end) {
        segment.complete = true;
        break;
      }
      try {
        final response = await http.openRange(
          url,
          headers: headers,
          start: start,
          end: segment.end,
          cancelToken: cancelToken,
        );
        if (response.statusCode == 200) {
          unawaited(response.stream.drain<void>().catchError((_) {}));
          throw const _RangeIgnored();
        }
        final range = response.contentRange;
        if (range == null || range.start != start) {
          unawaited(response.stream.drain<void>().catchError((_) {}));
          throw const DownloadException('服务器返回的 Range 区间不正确');
        }
        var offset = start;
        var fetched = 0;
        await for (final chunk in response.stream) {
          cancelToken.throwIfCancelled();
          if (chunk.isEmpty) continue;
          final remaining = segment.end - offset + 1;
          final take = math.min(chunk.length, remaining);
          if (take <= 0) break;
          await writeGate.run(() async {
            await raf.setPosition(offset);
            await raf.writeFrom(chunk, 0, take);
            if (fetched + take >= 1024 * 1024) {
              await raf.flush();
            }
          });
          offset += take;
          fetched += take;
          segment.received += take;
          onBytes(take);
          if (segment.received >= segment.length) {
            segment.complete = true;
          }
          if (fetched >= 1024 * 1024) {
            onFlushed(segment.received);
            fetched = 0;
          }
          if (segment.complete) break;
        }
        await writeGate.run(raf.flush);
        onFlushed(segment.received);
        if (!segment.complete) {
          throw const DownloadException('连接提前结束');
        }
        return;
      } catch (error) {
        cancelToken.throwIfCancelled();
        if (error is _RangeIgnored) rethrow;
        if (error is DownloadException &&
            (error.message.contains('过期') ||
                error.message.contains('无权') ||
                error.message.contains('HTTP 404'))) {
          rethrow;
        }
        attempt++;
        if (attempt >= 4) {
          throw DownloadException('分片下载失败：$error');
        }
        await Future<void>.delayed(
          Duration(milliseconds: 500 * (1 << attempt)),
        );
      }
    }
  }

  Future<DownloadEngineResult> _downloadSingle({
    required Uri url,
    required Map<String, String> headers,
    required DownloadManifestStore store,
    required DownloadCancelToken cancelToken,
    required void Function(int downloaded, int connections) onProgress,
    bool forceRestart = false,
  }) async {
    await Directory(store.workDir).create(recursive: true);
    if (forceRestart && await store.partFile.exists()) {
      await store.partFile.delete();
    }
    final response = await http.openStream(
      url,
      headers: headers,
      cancelToken: cancelToken,
    );
    final raf = await store.partFile.open(mode: FileMode.writeOnly);
    var downloaded = 0;
    try {
      await for (final chunk in response.stream) {
        cancelToken.throwIfCancelled();
        await raf.writeFrom(chunk);
        downloaded += chunk.length;
        onProgress(downloaded, 1);
      }
      await raf.flush();
    } finally {
      await raf.close();
    }
    if (downloaded == 0) {
      throw const DownloadException('下载内容为空');
    }
    return DownloadEngineResult(filePath: store.partPath, rangeIgnored: true);
  }

  void dispose() => http.close();
}
