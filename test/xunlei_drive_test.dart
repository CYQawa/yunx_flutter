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
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/cloud/xunlei_drive_provider.dart';
import 'package:yunx/data/network/xunlei_api.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object payload) => ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Dio _dioWith(_FakeAdapter adapter) {
  final dio = Dio(
    BaseOptions(
      responseType: ResponseType.plain,
      validateStatus: (_) => true,
    ),
  );
  dio.httpClientAdapter = adapter;
  return dio;
}

Map<String, dynamic> _body(RequestOptions options) {
  final data = options.data;
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return Map<String, dynamic>.from(data);
  if (data is String) return jsonDecode(data) as Map<String, dynamic>;
  return const {};
}

Account _account() => Account(
      id: 'xunlei:1',
      platform: 'xunlei',
      nickname: '迅雷用户',
      remark: '',
      isPrimary: true,
      kind: CredentialKind.token,
      credential: const {
        'accessToken': 'AT',
        'refreshToken': 'RT',
        'deviceId': 'DEV',
        'captchaToken': 'OLD',
        'userId': '42',
      },
      status: AccountStatus.active,
      updatedAt: DateTime(2026),
    );

void main() {
  test('分享：匿名参数、pass_code_token 与文件字段', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/drive/v1/share');
      expect(options.uri.queryParameters['share_id'], 'share1');
      expect(options.uri.queryParameters['pass_code'], 'a1B2');
      expect(options.headers['Authorization'], isNull);
      return _json({
        'title': '迅雷分享',
        'share_status': 'PASS_CODE_OK',
        'pass_code_token': 'PCT',
        'next_page_token': '',
        'files': [
          {
            'id': 'f1',
            'name': '视频.mp4',
            'size': 2048,
            'kind': 'drive#file',
            'parent_id': '',
            'modified_time': '2026-01-01T00:00:00Z',
          },
          {
            'id': 'd1',
            'name': '文件夹',
            'kind': 'drive#folder',
            'parent_id': '',
          },
        ],
      });
    });
    final api = XunleiApi(dio: _dioWith(adapter));

    final result = await api.getShare(
      shareId: 'share1',
      passCode: 'a1B2',
      accessToken: '',
      deviceId: 'DEV',
      captchaToken: '',
    );
    expect(result.title, '迅雷分享');
    expect(result.passCodeToken, 'PCT');
    expect(result.files[0].name, '视频.mp4');
    expect(result.files[0].size, 2048);
    expect(result.files[1].isDir, isTrue);
  });

  test('个人盘请求带 Bearer/设备/验证码头，建目录体对齐原版', () async {
    final adapter = _FakeAdapter((options) {
      if (options.method == 'GET') {
        expect(options.uri.path, '/drive/v1/files');
        expect(options.headers['Authorization'], 'Bearer AT');
        expect(options.headers['X-Device-Id'], 'DEV');
        expect(options.headers['X-Captcha-Token'], 'OLD');
        expect(options.uri.queryParameters['parent_id'], '');
        return _json({
          'files': [
            {
              'id': 'f1',
              'name': '文档.pdf',
              'size': 4096,
              'kind': 'drive#file',
            },
          ],
          'next_page_token': '',
        });
      }
      expect(options.method, 'POST');
      final body = _body(options);
      expect(body['kind'], 'drive#folder');
      expect(body['name'], '新目录');
      expect(body['parent_id'], '');
      expect(body['space'], '');
      return _json({'id': 'dir1'});
    });
    final api = XunleiApi(dio: _dioWith(adapter));

    final files = await api.getFiles(
      parentId: '',
      accessToken: 'AT',
      deviceId: 'DEV',
      captchaToken: 'OLD',
      userId: '42',
    );
    expect(files.single.name, '文档.pdf');

    final id = await api.createFolder(
      name: '新目录',
      parentId: '',
      accessToken: 'AT',
      deviceId: 'DEV',
      captchaToken: 'OLD',
      userId: '42',
    );
    expect(id, 'dir1');
  });

  test('captcha_invalid 自动重签并重试一次', () async {
    var filesCalls = 0;
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/drive/v1/files') {
        filesCalls++;
        if (filesCalls == 1) {
          expect(options.headers['X-Captcha-Token'], 'OLD');
          return _json({'error': 'captcha_invalid'});
        }
        expect(options.headers['X-Captcha-Token'], 'NEW');
        return _json({
          'files': <Object>[],
          'next_page_token': '',
        });
      }
      if (options.uri.path == '/v1/shield/captcha/init') {
        return _json({'captcha_token': 'NEW'});
      }
      return _json({'error': 'unexpected'});
    });
    final provider = XunleiDriveProvider(
      api: XunleiApi(dio: _dioWith(adapter)),
    );

    final files = await provider.listCloudFiles(
      account: _account(),
      dirFid: '',
    );
    expect(files, isEmpty);
    expect(filesCalls, 2);
  });

  test('文件详情解析 links.application/octet-stream.url', () async {
    final adapter = _FakeAdapter((_) => _json({
          'id': 'f1',
          'name': '视频.mp4',
          'size': 2048,
          'links': {
            'application/octet-stream': {
              'url': 'https://cdn.example.com/xunlei',
            },
          },
        }));
    final api = XunleiApi(dio: _dioWith(adapter));

    final link = await api.getFileDetail(
      fileId: 'f1',
      accessToken: 'AT',
      deviceId: 'DEV',
      captchaToken: 'OLD',
      userId: '42',
    );
    expect(link.url, 'https://cdn.example.com/xunlei');
    expect(link.fileName, '视频.mp4');
  });
}
