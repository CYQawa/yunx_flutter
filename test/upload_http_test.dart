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
}
