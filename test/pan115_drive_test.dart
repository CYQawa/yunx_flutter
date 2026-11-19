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
import 'package:yunx/data/cloud/pan115_drive_provider.dart';
import 'package:yunx/data/network/pan115_api.dart';
import 'package:yunx/data/network/pan115_crypto.dart';
import 'package:yunx/data/network/quark_models.dart';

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

ResponseBody _json(Object payload, {int statusCode = 200, Map<String, List<String>>? headers}) =>
    ResponseBody.fromString(
      jsonEncode(payload),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        ...?headers,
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

void main() {
  test('电脑端请求编码：16 字节 key、128 字节 RSA 分块', () {
    final key = Pan115Crypto.newKey();
    expect(key.length, 16);
    final encoded = Pan115Crypto.encode('{"pickcode":"abc123"}', key);
    expect(encoded, isNotEmpty);
    final raw = base64.decode(encoded);
    expect(raw.length % 128, 0);
  });

  test('分享列表：分页参数、分享者 UID、目录/文件字段', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/share/snap');
      expect(options.uri.queryParameters['share_code'], 'swabc');
      expect(options.uri.queryParameters['receive_code'], 'a1B2');
      expect(options.uri.queryParameters['cid'], '0');
      return _json({
        'state': true,
        'data': {
          'count': 2,
          'shareinfo': {'share_title': '115 分享', 'share_state': 1},
          'userinfo': {'user_id': '9988'},
          'list': [
            {
              'fc': 0,
              'cid': '2',
              'n': '目录',
              't': '2026-01-01',
            },
            {
              'fc': 1,
              'fid': '1',
              'n': '视频.mp4',
              's': 2048,
              't': '2026-01-02',
            },
          ],
        },
      });
    });
    final api = Pan115Api(dio: _dioWith(adapter));

    final page = await api.getSharePage(
      shareCode: 'swabc',
      receiveCode: 'a1B2',
      cid: '0',
      cookie: '',
    );
    expect(page.userId, '9988');
    expect(page.title, '115 分享');
    expect(page.files[0].isDir, isTrue);
    expect(page.files[0].fid, '2');
    expect(page.files[1].fid, '1');
    expect(page.files[1].size, 2048);
  });

  test('分享直链：user_id 参数与 CDN Cookie', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/share/downurl');
      expect(options.uri.queryParameters['user_id'], '9988');
      expect(options.uri.queryParameters['share_code'], 'swabc');
      expect(options.uri.queryParameters['file_id'], '1');
      expect(options.uri.queryParameters['receive_code'], 'a1B2');
      return _json(
        {
          'state': true,
          'data': {
            'file_url_302': 'https://cdn.example.com/115',
            'fn': '视频.mp4',
            'fs': '2048',
          },
        },
        headers: {
          'set-cookie': [
            'ABCDEF=1; Path=/video/; HttpOnly',
          ],
        },
      );
    });
    final api = Pan115Api(dio: _dioWith(adapter));

    final link = await api.getShareDownloadLink(
      shareCode: 'swabc',
      receiveCode: 'a1B2',
      userId: '9988',
      file: const ShareFile(
        fid: '1',
        name: '视频.mp4',
        size: 2048,
        isDir: false,
        fidToken: '',
        updatedAt: '',
      ),
      cookie: '',
    );
    expect(link.url, 'https://cdn.example.com/115');
    expect(link.cookie, 'ABCDEF=1');
    expect(link.fileName, '视频.mp4');
  });

  test('个人盘列表：文件夹 cid、文件 fid/pickcode', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/files');
      expect(options.uri.queryParameters['cid'], '0');
      return _json({
        'state': true,
        'count': 2,
        'data': [
          {'cid': '2', 'n': '目录', 'pid': '0'},
          {'fid': '1', 'n': '文档.pdf', 's': 4096, 'pc': 'pick1', 'cid': '0'},
        ],
      });
    });
    final api = Pan115Api(dio: _dioWith(adapter));

    final files = await api.listFiles(cid: '0', cookie: 'UID=123');
    expect(files[0].isDir, isTrue);
    expect(files[0].fid, '2');
    expect(files[1].fid, '1');
    expect(files[1].fidToken, 'pick1');
    expect(files[1].size, 4096);
  });

  test('电脑端取链失败时回退网页接口', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/app/chrome/downurl') {
        return _json({'state': false, 'errno': 50029, 'error': 'version'});
      }
      if (options.uri.path == '/files/download') {
        expect(options.uri.queryParameters['pickcode'], 'pick1');
        return _json(
          {
            'state': true,
            'data': {
              'file_url': 'https://cdn.example.com/fallback',
              'file_name': '文档.pdf',
              'file_size': 4096,
            },
          },
          headers: {
            'set-cookie': ['CDN=1; Path=/doc/; HttpOnly'],
          },
        );
      }
      return _json({'state': false});
    });
    final api = Pan115Api(dio: _dioWith(adapter));

    final link = await api.getDownloadLink(
      file: const ShareFile(
        fid: '1',
        name: '文档.pdf',
        size: 4096,
        isDir: false,
        fidToken: 'pick1',
        updatedAt: '',
      ),
      cookie: 'UID=123',
    );
    expect(link.url, 'https://cdn.example.com/fallback');
    expect(link.cookie, 'CDN=1');
  });

  test('Provider：分享会话先探分享者 UID，游客可取直链', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/share/snap') {
        return _json({
          'state': true,
          'data': {
            'count': 1,
            'shareinfo': {'share_title': '115 分享'},
            'userinfo': {'user_id': '9988'},
            'list': [
              {'fc': 1, 'fid': '1', 'n': '视频.mp4', 's': 2048},
            ],
          },
        });
      }
      if (options.uri.path == '/share/downurl') {
        return _json({
          'state': true,
          'data': {
            'file_url_302': 'https://cdn.example.com/video',
            'fn': '视频.mp4',
            'fs': '2048',
          },
        });
      }
      return _json({'state': false});
    });
    final provider = Pan115DriveProvider(api: Pan115Api(dio: _dioWith(adapter)));

    final session = await provider.createShareSession(shareId: 'swabc', pwd: '');
    expect(session.title, '115 分享');
    final files = await provider.listShareFiles(
      session: session,
      dirFid: '0',
    );
    expect(files.single.name, '视频.mp4');
    final link = await provider.getShareDownloadLink(
      session: session,
      file: files.single,
    );
    expect(link.url, 'https://cdn.example.com/video');
  });
}
