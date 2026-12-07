/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/developer/developer_api.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.payload);

  final Object payload;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    final Object value = payload;
    final text = value is String ? value : jsonEncode(value);
    return ResponseBody.fromString(
      text,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

DeveloperApi _api(_Adapter adapter) {
  final dio = Dio(
    BaseOptions(
      baseUrl: DeveloperApi.baseUrl,
      validateStatus: (_) => true,
      responseType: ResponseType.plain,
    ),
  )..httpClientAdapter = adapter;
  return DeveloperApi(dio: dio);
}

Map<String, Object?> _envelope(List<Object?> list) => {
  'success': true,
  'code': 0,
  'message': 'ok',
  'data': {'total': list.length, 'list': list},
};

void main() {
  setUp(DeveloperApi.clearCache);
  tearDown(DeveloperApi.clearCache);

  test('解析开发者列表、空头像与空简介', () async {
    final api = _api(
      _Adapter(
        _envelope([
          {
            'id': 'dev_a',
            'name': 'CYQawa',
            'bio': '客户端与后端开发',
            'avatarUrl': 'https://example.com/a.png',
            'qrImage': 'https://example.com/a.webp',
            'sortOrder': 0,
          },
          {
            'id': 'dev_b',
            'name': '另一位开发者',
            'bio': '',
            'avatarUrl': null,
            'qrImage': 'https://example.com/b.webp',
            'sortOrder': 10,
          },
        ]),
      ),
    );

    final list = await api.fetchDevelopers();
    expect(list, hasLength(2));
    expect(list.first.displayName, 'CYQawa');
    expect(list[1].avatarUrl, isNull);
    expect(list[1].bio, isEmpty);
    expect(list[1].sortOrder, 10);
  });

  test('空列表不是错误', () async {
    final list = await _api(_Adapter(_envelope([]))).fetchDevelopers();
    expect(list, isEmpty);
  });

  test('缺少 id 或赞赏码的条目会被跳过', () async {
    final list = await _api(
      _Adapter(
        _envelope([
          {'id': '', 'name': '坏数据', 'qrImage': 'https://example.com/a.png'},
          {'id': 'dev_b', 'name': '无赞赏码', 'qrImage': ''},
          {'id': 'dev_c', 'name': '正常', 'qrImage': 'https://example.com/c.png'},
        ]),
      ),
    ).fetchDevelopers();
    expect(list.map((item) => item.id), ['dev_c']);
  });

  test('业务错误透出服务端 message', () async {
    final adapter = _Adapter({
      'success': false,
      'code': 500,
      'message': '服务端维护中',
      'data': null,
    });
    expect(
      () => _api(adapter).fetchDevelopers(),
      throwsA(
        isA<DeveloperApiException>().having(
          (error) => error.message,
          'message',
          '服务端维护中',
        ),
      ),
    );
  });

  test('列表在 10 分钟缓存内不重复请求，force 可绕过', () async {
    final adapter = _Adapter(_envelope([]));
    final api = _api(adapter);
    await api.fetchDevelopers();
    await api.fetchDevelopers();
    expect(adapter.calls, 1);
    await api.fetchDevelopers(force: true);
    expect(adapter.calls, 2);
  });
}
