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
import 'package:yunx/data/network/ilanzou_api.dart';
import 'package:yunx/data/upload/upload_http.dart';
import 'package:yunx/data/upload/upload_io.dart';
import 'package:yunx/data/upload/upload_models.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('yunx_upload_plan_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<List<int>> buildMultipart({
    required String boundary,
    required Map<String, String> fields,
    required UploadIo io,
    required String fileField,
  }) async {
    final chunks = <int>[];
    await for (final chunk in UploadMultipart.stream(
      boundary: boundary,
      fields: fields,
      io: io,
      fileField: fileField,
    )) {
      chunks.addAll(chunk);
    }
    return chunks;
  }

  test('Lanzou 上传的 multipart 长度、字段顺序与文件字节一致', () async {
    final file = File('${tempDir.path}/movie.rar');
    final fileBytes = utf8.encode('YunX-Lanzou-upload-payload-0123456789' * 64);
    await file.writeAsBytes(fileBytes);
    final source = UploadSource(
      path: file.path,
      name: 'movie.rar',
      size: fileBytes.length,
      mimeType: 'application/octet-stream',
    );
    final io = UploadIo(
      source: source,
      cancelToken: UploadCancelToken(),
      onProgress: (_, _) {},
    );
    const boundary = '----YunXTestBoundary';
    final fields = <String, String>{
      'task': '1',
      'vie': '2',
      've': '2',
      'id': 'WU_FILE_0',
      'name': 'movie.rar',
      'folder_id_bb_n': '-1',
    };

    final expectedLength = UploadMultipart.length(
      boundary: boundary,
      fields: fields,
      file: source,
      fileField: 'upload_file',
    );
    final bytes = await buildMultipart(
      boundary: boundary,
      fields: fields,
      io: io,
      fileField: 'upload_file',
    );

    expect(bytes.length, expectedLength);

    final text = latin1.decode(bytes);
    var previous = -1;
    for (final name in fields.keys) {
      final index = text.indexOf('name="$name"');
      expect(index, greaterThan(previous), reason: '字段顺序错误：$name');
      previous = index;
    }
    expect(text, contains('name="upload_file"; filename="movie.rar"'));
    expect(text, contains('Content-Type: application/octet-stream'));
    expect(bytes.sublist(bytes.length - 2), [13, 10]);

    final fileHeader = text.indexOf('filename="movie.rar"');
    final fileStart = text.indexOf('\r\n\r\n', fileHeader) + 4;
    expect(bytes.sublist(fileStart, fileStart + fileBytes.length), fileBytes);
  });

  test('ILanzou 小文件表单的 multipart 字段顺序与长度一致', () async {
    final file = File('${tempDir.path}/quick.rar');
    final fileBytes = utf8.encode('YunX-ILanzou-form-payload' * 32);
    await file.writeAsBytes(fileBytes);
    final source = UploadSource(
      path: file.path,
      name: 'quick.rar',
      size: fileBytes.length,
      mimeType: 'application/octet-stream',
    );
    final io = UploadIo(
      source: source,
      cancelToken: UploadCancelToken(),
      onProgress: (_, _) {},
    );
    const boundary = '----YunXILanzouBoundary';
    final fields = <String, String>{
      'token': 'up-token-value',
      'key': 'disk/2026/11/28/account/1700000000000.rar',
      'fname': 'quick.rar',
    };

    final expectedLength = UploadMultipart.length(
      boundary: boundary,
      fields: fields,
      file: source,
      fileField: 'file',
    );
    final bytes = await buildMultipart(
      boundary: boundary,
      fields: fields,
      io: io,
      fileField: 'file',
    );

    expect(bytes.length, expectedLength);
    final text = latin1.decode(bytes);
    final token = text.indexOf('name="token"');
    final key = text.indexOf('name="key"');
    final fname = text.indexOf('name="fname"');
    expect(token, greaterThanOrEqualTo(0));
    expect(key, greaterThan(token));
    expect(fname, greaterThan(key));
    expect(text, contains('name="file"; filename="quick.rar"'));
    final fileHeader = text.indexOf('filename="quick.rar"');
    final fileStart = text.indexOf('\r\n\r\n', fileHeader) + 4;
    expect(bytes.sublist(fileStart, fileStart + fileBytes.length), fileBytes);
  });

  test('空文件的 multipart 长度与流一致', () async {
    final file = File('${tempDir.path}/empty.rar');
    await file.writeAsBytes(const []);
    final source = UploadSource(
      path: file.path,
      name: 'empty.rar',
      size: 0,
      mimeType: 'application/octet-stream',
    );
    final io = UploadIo(
      source: source,
      cancelToken: UploadCancelToken(),
      onProgress: (_, _) {},
    );
    const boundary = '----YunXEmptyBoundary';
    final fields = <String, String>{
      'task': '1',
      'name': 'empty.rar',
      'folder_id_bb_n': '-1',
    };

    final expectedLength = UploadMultipart.length(
      boundary: boundary,
      fields: fields,
      file: source,
      fileField: 'upload_file',
    );
    final bytes = await buildMultipart(
      boundary: boundary,
      fields: fields,
      io: io,
      fileField: 'upload_file',
    );

    expect(bytes.length, expectedLength);
  });

  test('ILanzou 上传大小按 KiB 向上取整且最小为 1', () {
    expect(ILanzouApi.uploadSizeKiB(0), 1);
    expect(ILanzouApi.uploadSizeKiB(1), 1);
    expect(ILanzouApi.uploadSizeKiB(1023), 1);
    expect(ILanzouApi.uploadSizeKiB(1024), 1);
    expect(ILanzouApi.uploadSizeKiB(1025), 2);
    expect(ILanzouApi.uploadSizeKiB(8 * 1024 * 1024), 8192);
    expect(ILanzouApi.uploadSizeKiB(8 * 1024 * 1024 + 1), 8193);
  });
}
