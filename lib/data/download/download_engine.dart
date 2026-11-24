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

class _TakenSegment {
  const _TakenSegment(this.segment, {required this.fromTail});

  final DownloadSegment segment;
  final bool fromTail;
}

class _SegmentQueue {
  _SegmentQueue({required this.manifest, required this.allocator});

  final DownloadManifest manifest;
  final DynamicChunkAllocator? allocator;
  final List<DownloadSegment> _priority = [];
  int _cursor = 0;

  void addPriority(Iterable<DownloadSegment> segments) {
    _priority.addAll(segments.where((segment) => !segment.complete));
  }

  _TakenSegment? take({
    required double bytesPerSecond,
    required int activeWorkers,
  }) {
    while (_priority.isNotEmpty) {
      final segment = _priority.removeAt(0);
      if (segment.complete || segment.assigned) continue;
      segment.assigned = true;
      return _TakenSegment(segment, fromTail: false);
    }
    while (_cursor < manifest.segments.length) {
      final segment = manifest.segments[_cursor++];
      if (segment.complete || segment.assigned) continue;
      segment.assigned = true;
      return _TakenSegment(segment, fromTail: false);
    }
    final tail = allocator;
    if (tail == null || !tail.hasRemaining) return null;
    final segment = tail.take(
      bytesPerSecond: bytesPerSecond,
      activeWorkers: activeWorkers,
    );
    if (segment == null) return null;
    manifest.segments.add(segment);
    if (segment.end + 1 > manifest.allocatedEnd) {
      manifest.allocatedEnd = segment.end + 1;
    }
    segment.assigned = true;
    return _TakenSegment(segment, fromTail: true);
  }
}

class DownloadEngine {
  DownloadEngine({DownloadHttpClient? http, this.maxConnections = 32})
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
    int? maxConnections,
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
        maxConnections: maxConnections,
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
    int? maxConnections,
  }) async {
    await Directory(store.workDir).create(recursive: true);
    final total = probe.totalSize;
    final workers = (maxConnections ?? this.maxConnections)
        .clamp(1, SegmentPlanner.maxConnections)
        .clamp(1, math.max(1, (total / SegmentPlanner.elasticMin).ceil()))
        .toInt();
    var manifest = await store.load();
    if (manifest == null ||
        !manifest.validFor(total, probe.etag, probe.lastModified)) {
      final plan = SegmentPlanner.planAdaptive(total, connections: workers);
      manifest = DownloadManifest(
        totalSize: total,
        etag: probe.etag,
        lastModified: probe.lastModified,
        segments: plan.segments,
        allocatedEnd: plan.mainEnd,
      );
      if (await store.partFile.exists()) {
        await store.partFile.delete();
      }
      await store.save(manifest);
    }

    final raf = await store.partFile.open(mode: FileMode.append);
    await raf.truncate(total);
    final writeGate = _WriteGate();
    final nextIndex = manifest.segments.isEmpty
        ? 0
        : manifest.segments.map((segment) => segment.index).reduce(math.max) +
              1;
    var nextId = nextIndex;
    int nextIndexOf() => nextId++;
    final allocator = manifest.allocatedEnd < total
        ? DynamicChunkAllocator(
            totalSize: total,
            connections: workers,
            startOffset: manifest.allocatedEnd,
            startIndex: nextIndexOf(),
          )
        : null;
    final queue = _SegmentQueue(manifest: manifest, allocator: allocator);
    var active = 0;
    var downloaded = manifest.segments.fold<int>(
      0,
      (sum, segment) => sum + segment.persistedReceived,
    );
    final started = DateTime.now();
    Timer? manifestTimer;
    var saveTail = Future<void>.value();

    Future<void> persist() {
      final save = saveTail.then((_) => store.save(manifest!));
      saveTail = save.catchError((_) {});
      return save;
    }

    manifestTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(persist());
    });

    double averageSpeed() {
      final elapsed = DateTime.now().difference(started).inMilliseconds / 1000;
      if (elapsed <= 0) return 0;
      return downloaded / elapsed;
    }

    Object? failure;
    Future<void> worker() async {
      while (!cancelToken.isCancelled && failure == null) {
        active++;
        try {
          final item = queue.take(
            bytesPerSecond: averageSpeed(),
            activeWorkers: active,
          );
          if (item == null) break;
          final segment = item.segment;
          if (item.fromTail) {
            await persist();
          }
          final splits = await _fetchSegment(
            url: url,
            headers: headers,
            segment: segment,
            raf: raf,
            writeGate: writeGate,
            cancelToken: cancelToken,
            nextIndex: nextIndexOf,
            peerSpeed: averageSpeed,
            onBytes: (bytes) {
              downloaded += bytes;
              onProgress(downloaded, active);
            },
            onFlushed: (persisted) {
              segment.persistedReceived = persisted;
              segment.received = persisted;
            },
          );
          if (splits.isNotEmpty) {
            manifest!.segments.addAll(splits);
            queue.addPriority(splits);
          }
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
      onProgress(downloaded, 0);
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

  Future<List<DownloadSegment>> _fetchSegment({
    required Uri url,
    required Map<String, String> headers,
    required DownloadSegment segment,
    required RandomAccessFile raf,
    required _WriteGate writeGate,
    required DownloadCancelToken cancelToken,
    required int Function() nextIndex,
    required double Function() peerSpeed,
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
      DownloadHttpResponse? response;
      Timer? watchdog;
      var preempted = false;
      final receivedAtStart = segment.received;
      final attemptStarted = DateTime.now();
      try {
        response = await http.openRange(
          url,
          headers: headers,
          start: start,
          end: segment.end,
          cancelToken: cancelToken,
        );
        if (response.statusCode == 200) {
          response.abort?.call();
          throw const _RangeIgnored();
        }
        final range = response.contentRange;
        if (range == null || range.start != start) {
          response.abort?.call();
          throw const DownloadException('服务器返回的 Range 区间不正确');
        }
        final activeResponse = response;
        watchdog = Timer.periodic(const Duration(seconds: 1), (_) {
          if (preempted || segment.preemptCount >= 3) return;
          final elapsed = DateTime.now().difference(attemptStarted).inSeconds;
          final remaining =
              segment.end - start + 1 - (segment.received - receivedAtStart);
          final endgame = remaining <= 256 * 1024;
          final minAge = endgame ? 3 : 5;
          if (elapsed < minAge || remaining <= 128 * 1024) return;
          final speed =
              (segment.received - receivedAtStart) / math.max(elapsed, 1);
          final threshold = math.max(12 * 1024, peerSpeed() / 2);
          if (speed < threshold) {
            preempted = true;
            activeResponse.abort?.call();
          }
        });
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
        if (preempted) {
          final end = segment.end;
          final consumed = start + (segment.received - receivedAtStart);
          segment.end = consumed - 1;
          segment.complete = true;
          segment.persistedReceived = segment.received;
          return _splitRemaining(segment, end, nextIndex);
        }
        if (!segment.complete) {
          throw const DownloadException('连接提前结束');
        }
        return const [];
      } catch (error) {
        cancelToken.throwIfCancelled();
        if (error is _RangeIgnored) rethrow;
        if (preempted) {
          await writeGate.run(raf.flush);
          final end = segment.end;
          final consumed = start + (segment.received - receivedAtStart);
          if (consumed > start) {
            segment.end = consumed - 1;
            segment.complete = true;
            segment.persistedReceived = segment.received;
            return _splitRemaining(segment, end, nextIndex);
          }
        }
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
      } finally {
        watchdog?.cancel();
        response?.detach?.call();
      }
    }
    return const [];
  }

  /// 将一个慢分片的剩余区间拆成小块；原分片已经缩短到已写入位置。
  List<DownloadSegment> _splitRemaining(
    DownloadSegment segment,
    int oldEnd,
    int Function() nextIndex,
  ) {
    const size = 512 * 1024;
    final result = <DownloadSegment>[];
    var start = segment.end + 1;
    while (start <= oldEnd) {
      final end = math.min(oldEnd, start + size - 1);
      result.add(
        DownloadSegment(
          index: nextIndex(),
          start: start,
          end: end,
          preemptCount: segment.preemptCount + 1,
        ),
      );
      start = end + 1;
    }
    return result;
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
      response.detach?.call();
      await raf.close();
    }
    if (downloaded == 0) {
      throw const DownloadException('下载内容为空');
    }
    return DownloadEngineResult(filePath: store.partPath, rangeIgnored: true);
  }

  void dispose() => http.close();
}
