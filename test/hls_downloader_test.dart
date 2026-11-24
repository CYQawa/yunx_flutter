/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/download/download_models.dart';
import 'package:yunx/data/download/hls_downloader.dart';

void main() {
  test('HLS 顺序下载 init 与全部分片', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final path = request.uri.path;
      if (path == '/media.m3u8') {
        request.response
          ..headers.contentType = ContentType(
            'application',
            'vnd.apple.mpegurl',
          )
          ..write(
            '#EXTM3U\n#EXT-X-MAP:URI="init.bin"\n#EXTINF:1,\na.bin\n#EXTINF:1,\nb.bin\n#EXT-X-ENDLIST\n',
          );
      } else if (path == '/init.bin') {
        request.response.add([1, 2]);
      } else if (path == '/a.bin') {
        request.response.add([3]);
      } else if (path == '/b.bin') {
        request.response.add([4]);
      } else {
        request.response.statusCode = 404;
      }
      await request.response.close();
    });

    final dir = await Directory.systemTemp.createTemp('yunx-hls-test');
    addTearDown(() => dir.delete(recursive: true));
    final downloader = HlsDownloader();
    addTearDown(downloader.dispose);
    var segments = 0;
    final path = await downloader.download(
      url: Uri.parse('http://${server.address.host}:${server.port}/media.m3u8'),
      headers: const {'X-Test': '1'},
      workDir: dir.path,
      cancelToken: DownloadCancelToken(),
      onProgress: (_, done) => segments = done,
    );
    expect(await File(path).readAsBytes(), [1, 2, 3, 4]);
    expect(segments, 2);
  });

  test('HLS 拒绝加密播放列表', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response
        ..headers.contentType = ContentType('application', 'vnd.apple.mpegurl')
        ..write(
          '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="k"\n#EXTINF:1,\na.bin\n',
        );
      await request.response.close();
    });
    final dir = await Directory.systemTemp.createTemp('yunx-hls-test');
    addTearDown(() => dir.delete(recursive: true));
    final downloader = HlsDownloader();
    addTearDown(downloader.dispose);
    expect(
      () => downloader.download(
        url: Uri.parse(
          'http://${server.address.host}:${server.port}/media.m3u8',
        ),
        headers: const {},
        workDir: dir.path,
        cancelToken: DownloadCancelToken(),
        onProgress: (_, _) {},
      ),
      throwsA(isA<DownloadException>()),
    );
  });
}
