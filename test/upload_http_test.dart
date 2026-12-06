/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/upload/upload_http.dart';
import 'package:yunx/data/upload/upload_models.dart';

void main() {
  test('UploadHttp 流式发送 body 并读取响应', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final received = <int>[];
    final requestSeen = Completer<void>();
    server.listen((request) async {
      await for (final chunk in request) {
        received.addAll(chunk);
      }
      requestSeen.complete();
      request.response.statusCode = 200;
      request.response.write('ok');
      await request.response.close();
    });

    final token = UploadCancelToken();
    var sent = 0;
    final response = await UploadHttp().send(
      method: 'PUT',
      url: 'http://127.0.0.1:${server.port}/upload',
      headers: {'X-Test': '1'},
      body: Stream<List<int>>.fromIterable([
        [1, 2, 3],
        [4, 5],
      ]),
      contentLength: 5,
      cancelToken: token,
      onSent: (value) => sent = value,
    );
    await requestSeen.future;

    expect(response.statusCode, 200);
    expect(response.text, 'ok');
    expect(received, [1, 2, 3, 4, 5]);
    expect(sent, 5);
  });

  test('慢速接收端会让上传进度跟随网络，而不是瞬间到 100%', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final arrived = Completer<HttpRequest>();
    server.listen((request) {
      if (!arrived.isCompleted) arrived.complete(request);
    });

    const chunkSize = 64 * 1024;
    const chunkCount = 512; // 32MB，足以超过本机 socket 缓冲区
    const total = chunkSize * chunkCount;
    final chunk = List<int>.filled(chunkSize, 0);
    var sent = 0;
    final sendFuture = UploadHttp().send(
      method: 'PUT',
      url: 'http://127.0.0.1:${server.port}/upload',
      body: Stream<List<int>>.fromIterable(
        List<List<int>>.filled(chunkCount, chunk),
      ),
      contentLength: total,
      cancelToken: UploadCancelToken(),
      onSent: (value) => sent = value,
    );

    final request = await arrived.future;
    // 服务端故意不读 body，若客户端没有背压，32MB 会被一次性读进内存并回报 100%。
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(sent, lessThan(total));

    await request.drain<void>();
    request.response.statusCode = 200;
    await request.response.close();
    final response = await sendFuture.timeout(const Duration(seconds: 10));
    expect(response.statusCode, 200);
    expect(sent, total);
  });
}
