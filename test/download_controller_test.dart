/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/download/download_engine.dart';
import 'package:yunx/data/download/download_foreground.dart';
import 'package:yunx/data/download/download_manifest.dart';
import 'package:yunx/data/download/download_models.dart';
import 'package:yunx/data/download/download_repository.dart';
import 'package:yunx/data/download/download_storage.dart';
import 'package:yunx/data/download/segment_planner.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/features/download/download_controller.dart';

void main() {
  test('动态分片覆盖主池与弹性尾部且速度块不小于 64KB', () async {
    const total = 32 * 1024 * 1024;
    final plan = SegmentPlanner.planAdaptive(total, connections: 8);
    expect(plan.segments.first.start, 0);
    expect(plan.mainEnd, lessThan(total));
    expect(plan.segments.last.end + 1, plan.mainEnd);
    for (var i = 1; i < plan.segments.length; i++) {
      expect(plan.segments[i].start, plan.segments[i - 1].end + 1);
    }

    final allocator = DynamicChunkAllocator(
      totalSize: total,
      connections: 8,
      startOffset: plan.mainEnd,
      startIndex: plan.segments.length,
    );
    final tail = <DownloadSegment>[];
    while (true) {
      final segment = allocator.take(
        bytesPerSecond: 4 * 1024 * 1024,
        activeWorkers: 8,
      );
      if (segment == null) break;
      tail.add(segment);
      expect(segment.length, greaterThanOrEqualTo(64 * 1024));
    }
    expect(tail.first.start, plan.mainEnd);
    expect(tail.last.end, total - 1);
    for (var i = 1; i < tail.length; i++) {
      expect(tail[i].start, tail[i - 1].end + 1);
    }
  });

  test('暂停立即停止增长并保留进度，继续后字节一致', () async {
    final payload = Uint8List.fromList(
      List<int>.generate(6 * 1024 * 1024 + 173, (i) => i % 251),
    );
    final server = await _SlowRangeServer(payload).start();
    addTearDown(server.close);
    final temp = await Directory.systemTemp.createTemp('yunx_controller_');
    addTearDown(() => temp.delete(recursive: true));
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repository = DownloadRepository(db);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setDownloadThreads('', 4);
    final storage = _FakeStorage(temp.path);
    final controller = DownloadController(
      repository: repository,
      engine: DownloadEngine(maxConnections: 4),
      storage: storage,
      foreground: _FakeForeground(),
      tempRoot: () async => temp,
      settings: settings,
    );
    addTearDown(controller.dispose);
    await controller.start();
    final row = await controller.enqueue(
      DownloadRequest(
        url: server.uri.toString(),
        fileName: 'sample.bin',
        platform: '',
      ),
    );
    expect(row, isNotNull);
    final id = row!.id;

    await _waitFor(() {
      final downloaded = controller.stats[id]?.downloadedBytes ?? 0;
      return downloaded >= payload.length ~/ 4;
    });
    await controller.pause(id);
    final paused = await repository.byId(id);
    expect(paused, isNotNull);
    expect(paused!.status, DownloadStatus.paused);
    expect(paused.downloadedSize, greaterThan(0));
    final stats = controller.stats[id];
    expect(stats, isNotNull);
    expect(stats!.downloadedBytes, greaterThan(0));
    expect(stats.bytesPerSecond, 0);
    final frozen = paused.downloadedSize;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final afterPause = await repository.byId(id);
    expect(afterPause!.downloadedSize, frozen);

    await controller.resume(id);
    await _waitFor(() async {
      final current = await repository.byId(id);
      return current?.status == DownloadStatus.completed;
    });
    expect(storage.savedFile, isNotNull);
    expect(await File(storage.savedFile!).readAsBytes(), payload);
  }, timeout: const Timeout(Duration(minutes: 2)));
}

Future<void> _waitFor(FutureOr<bool> Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (DateTime.now().isBefore(deadline)) {
    if (await condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }
  fail('等待下载状态超时');
}

class _FakeStorage extends DownloadStorage {
  _FakeStorage(this.root);

  final String root;
  String? savedFile;

  @override
  Future<SavedDownload> save({
    required String path,
    required String fileName,
    required String mimeType,
  }) async {
    final target = p.join(root, 'saved_$fileName');
    await File(path).copy(target);
    savedFile = target;
    return SavedDownload(uri: target, fileName: fileName);
  }

  @override
  Future<void> delete({String uri = '', String path = ''}) async {}

  @override
  Future<void> open({
    String uri = '',
    String path = '',
    String mimeType = '',
  }) async {}
}

class _FakeForeground extends DownloadForeground {
  @override
  Future<void> start() async {}

  @override
  Future<void> update({
    required String title,
    required int progress,
    required String text,
  }) async {}

  @override
  Future<void> stop() async {}
}

class _SlowRangeServer {
  _SlowRangeServer(this.payload);

  final Uint8List payload;
  late HttpServer _server;

  Uri get uri => Uri.parse('http://127.0.0.1:${_server.port}/file.bin');

  Future<_SlowRangeServer> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      final response = request.response;
      response.headers.set('accept-ranges', 'bytes');
      response.headers.set('etag', '"yunx-slow"');
      response.headers.set('content-type', 'application/octet-stream');
      try {
        final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
        final match = rangeHeader == null
            ? null
            : RegExp(r'bytes=(\d+)-(\d+)').firstMatch(rangeHeader);
        var start = 0;
        var end = payload.length - 1;
        if (match != null) {
          start = int.parse(match.group(1)!);
          end = int.parse(match.group(2)!);
          response.statusCode = HttpStatus.partialContent;
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $start-$end/${payload.length}',
          );
        } else {
          response.statusCode = HttpStatus.ok;
        }
        response.contentLength = end - start + 1;
        var offset = start;
        while (offset <= end) {
          final next = (offset + 64 * 1024).clamp(offset, end + 1);
          response.add(payload.sublist(offset, next));
          await response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 8));
          offset = next;
        }
        await response.close();
      } catch (_) {
        try {
          await response.close();
        } catch (_) {}
      }
    });
    return this;
  }

  Future<void> close() async {
    await _server.close(force: true);
  }
}
