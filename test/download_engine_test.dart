/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/download/download_engine.dart';
import 'package:yunx/data/download/download_http.dart';
import 'package:yunx/data/download/download_manifest.dart';
import 'package:yunx/data/download/download_models.dart';
import 'package:yunx/data/download/download_path_policy.dart';
import 'package:yunx/data/download/http_range_policy.dart';
import 'package:yunx/data/download/segment_planner.dart';

void main() {
  test('HttpContentRange 严格校验', () {
    final range = HttpContentRange.parse('bytes 0-0/1234');
    expect(range, isNotNull);
    expect(range!.start, 0);
    expect(range.end, 0);
    expect(range.total, 1234);
    expect(HttpContentRange.parse('bytes 10-2/100'), isNull);
    expect(HttpContentRange.parse('bytes 5-9/*'), isNotNull);
  });

  test('分片计划覆盖全文件且不重叠', () {
    for (final total in [1, 1024, 4 * 1024 * 1024, 100 * 1024 * 1024]) {
      final segments = SegmentPlanner.plan(total);
      expect(segments.first.start, 0);
      expect(segments.last.end, total - 1);
      for (var i = 1; i < segments.length; i++) {
        expect(segments[i].start, segments[i - 1].end + 1);
      }
    }
  });

  test('文件名校验保留扩展名且拒绝路径穿越', () {
    expect(DownloadPathPolicy.sanitizeName('../a\\b:c.mp4'), '.._a_b_c.mp4');
    expect(
      DownloadPathPolicy.uniqueName('a.mp4', ['a.mp4', 'a (1).mp4']),
      'a (2).mp4',
    );
  });

  test('分段下载、断点续传和 Range 被忽略回退', () async {
    final payload = Uint8List.fromList(
      List<int>.generate(3 * 1024 * 1024 + 17, (i) => i % 251),
    );
    final server = await _RangeServer(payload).start();
    addTearDown(server.close);
    final client = DownloadHttpClient();
    addTearDown(client.close);
    final temp = await Directory.systemTemp.createTemp('yunx_engine_');
    addTearDown(() => temp.delete(recursive: true));
    final probe = await client.probe(
      server.uri,
      headers: const {},
      cancelToken: DownloadCancelToken(),
    );
    expect(probe.supportsRange, isTrue);
    expect(probe.totalSize, payload.length);

    final engine = DownloadEngine(http: client, maxConnections: 3);
    final store = DownloadManifestStore(temp.path);
    final token = DownloadCancelToken();
    var cancelled = false;
    try {
      await engine.download(
        url: server.uri,
        probe: probe,
        headers: const {},
        store: store,
        cancelToken: token,
        onProgress: (bytes, _) {
          if (!cancelled && bytes > 512 * 1024) {
            cancelled = true;
            token.cancel();
          }
        },
      );
    } on DownloadException catch (error) {
      expect(error.cancelled, isTrue);
    }
    final manifest = await store.load();
    expect(manifest, isNotNull);
    expect(manifest!.segments.any((e) => e.persistedReceived > 0), isTrue);

    final result = await engine.download(
      url: server.uri,
      probe: probe,
      headers: const {},
      store: store,
      cancelToken: DownloadCancelToken(),
      onProgress: (_, _) {},
    );
    expect(result.rangeIgnored, isFalse);
    expect(await File(result.filePath).readAsBytes(), payload);
    engine.dispose();
  });

  test('服务端忽略 Range 时回退单流', () async {
    final payload = Uint8List.fromList(
      List<int>.generate(700 * 1024, (i) => i % 239),
    );
    final server = await _RangeServer(payload, ignoreRange: true).start();
    addTearDown(server.close);
    final client = DownloadHttpClient();
    addTearDown(client.close);
    final temp = await Directory.systemTemp.createTemp('yunx_engine_');
    addTearDown(() => temp.delete(recursive: true));
    final engine = DownloadEngine(http: client, maxConnections: 4);
    final store = DownloadManifestStore(temp.path);
    final probe = DownloadProbe(
      finalUrl: server.uri.toString(),
      totalSize: payload.length,
      supportsRange: true,
      mimeType: 'application/octet-stream',
      etag: '',
      lastModified: '',
      suggestedFileName: 'a.bin',
    );
    final result = await engine.download(
      url: server.uri,
      probe: probe,
      headers: const {},
      store: store,
      cancelToken: DownloadCancelToken(),
      onProgress: (_, _) {},
    );
    expect(result.rangeIgnored, isTrue);
    expect(await File(result.filePath).readAsBytes(), payload);
    engine.dispose();
  });
}

class _RangeServer {
  _RangeServer(this.payload, {this.ignoreRange = false});

  final Uint8List payload;
  final bool ignoreRange;
  late HttpServer _server;

  Uri get uri => Uri.parse('http://127.0.0.1:${_server.port}/file.bin');

  Future<_RangeServer> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      final response = request.response;
      response.headers.set('accept-ranges', 'bytes');
      response.headers.set('etag', '"yunx-test"');
      response.headers.set('content-type', 'application/octet-stream');
      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      if (!ignoreRange && rangeHeader != null) {
        final match = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(rangeHeader);
        if (match != null) {
          final start = int.parse(match.group(1)!);
          final end = int.parse(match.group(2)!);
          final range = HttpContentRange.parse(
            'bytes $start-$end/${payload.length}',
          );
          if (range == null) {
            response.statusCode = HttpStatus.badRequest;
            await response.close();
            return;
          }
          response.statusCode = HttpStatus.partialContent;
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes ${range.start}-${range.end}/${payload.length}',
          );
          response.contentLength = range.end - range.start + 1;
          response.add(payload.sublist(range.start, range.end + 1));
          await response.close();
          return;
        }
      }
      response.statusCode = HttpStatus.ok;
      response.contentLength = payload.length;
      response.add(payload);
      await response.close();
    });
    return this;
  }

  Future<void> close() async {
    await _server.close(force: true);
  }
}
