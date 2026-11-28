/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/upload/upload_io.dart';
import 'package:yunx/data/upload/upload_models.dart';

void main() {
  test('UploadIo 支持区间读取与流式摘要', () async {
    final dir = await Directory.systemTemp.createTemp('yunx_upload_io');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/a.bin')
      ..writeAsBytesSync(utf8.encode('hello world'));
    final source = UploadSource(
      path: file.path,
      name: 'a.bin',
      size: 11,
      mimeType: 'application/octet-stream',
    );
    var sent = 0;
    final io = UploadIo(
      source: source,
      cancelToken: UploadCancelToken(),
      onProgress: (phase, value) => sent = value,
    );
    expect(utf8.decode(await io.read(start: 0, end: 5)), 'hello');
    expect(await io.digest('MD5'), '5eb63bbbe01eeed093cb22bb8f5acdc3');
    expect(sent, 0);
  });
}
