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
import 'package:material_ui/material_ui.dart';
import 'package:yunx/features/resolve/share_detail_page.dart';
import 'package:yunx/data/network/quark_api.dart';
import 'package:yunx/data/network/quark_models.dart';
import 'package:yunx/data/cloud/quark_drive_provider.dart';
import 'package:yunx/data/network/share_platform.dart';

/// 按请求 URL 返回固定响应，用来模拟夸克接口。
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(
  Object payload, {
  int statusCode = 200,
  Map<String, List<String>>? headers,
}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...?headers,
    },
  );
}

Dio dioWith(FakeAdapter adapter) {
  final dio = Dio(BaseOptions(
    responseType: ResponseType.json,
    validateStatus: (_) => true,
  ));
  dio.httpClientAdapter = adapter;
  return dio;
}

void main() {
  test('取分享凭证', () async {
    final api = QuarkApi(
      dio: dioWith(FakeAdapter((_) => jsonBody({
            'status': 200,
            'data': {'stoken': 'ST-1', 'title': '测试分享', 'first_fid': '0'},
          }))),
    );

    final session = await api.getShareToken('share1', null);
    expect(session.stoken, 'ST-1');
    expect(session.title, '测试分享');
  });

  test('服务端错误透出 message', () async {
    final api = QuarkApi(
      dio: dioWith(FakeAdapter((_) => jsonBody({
            'status': 410,
            'code': 41008,
            'message': '分享已失效',
          }))),
    );

    expect(
      () => api.getShareToken('share1', null),
      throwsA(isA<QuarkApiException>()
          .having((e) => e.message, 'message', '分享已失效')
          .having((e) => e.code, 'code', 41008)),
    );
  });

  test('列文件解析', () async {
    final api = QuarkApi(
      dio: dioWith(FakeAdapter((options) {
        expect(options.uri.queryParameters['pwd_id'], 'share1');
        expect(options.uri.queryParameters['stoken'], 'ST-1');
        return jsonBody({
          'status': 200,
          'data': {
            'list': [
              {
                'fid': 'f1',
                'file_name': '视频.mp4',
                'size': 2048,
                'dir': false,
                'share_fid_token': 't1',
              },
              {
                'fid': 'd1',
                'file_name': '文件夹',
                'dir': true,
                'share_fid_token': 'td',
              },
            ],
          },
        });
      })),
    );

    final files = await api.getShareFiles(shareId: 'share1', stoken: 'ST-1');
    expect(files, hasLength(2));
    expect(files[0].name, '视频.mp4');
    expect(files[0].size, 2048);
    expect(files[0].isDir, isFalse);
    expect(files[1].isDir, isTrue);
  });

  test('取直链并捕获游客 Cookie', () async {
    final api = QuarkApi(
      dio: dioWith(FakeAdapter((_) => jsonBody(
            {
              'status': 200,
              'code': 0,
              'data': [
                {
                  'fid': 'f1',
                  'file_name': '视频.mp4',
                  'download_url': 'https://cdn.example.com/x',
                  'size': 2048,
                }
              ],
            },
            headers: {
              'set-cookie': ['__pugs=GUEST1; Path=/; HttpOnly'],
            },
          ))),
    );

    final link = await api.getDownloadLink(
      fid: 'f1',
      fidToken: 't1',
      shareId: 'share1',
      stoken: 'ST-1',
    );
    expect(link.url, 'https://cdn.example.com/x');
    expect(link.cookie, '__pugs=GUEST1');
    expect(api.guestCookie, '__pugs=GUEST1');
  });

  test('游客大小超限给出可读提示', () async {
    final api = QuarkApi(
      dio: dioWith(FakeAdapter((_) => jsonBody({
            'status': 400,
            'code': 23018,
            'message': 'guest limit',
          }))),
    );

    expect(
      () => api.getDownloadLink(
        fid: 'f1',
        fidToken: 't1',
        shareId: 'share1',
        stoken: 'ST-1',
      ),
      throwsA(isA<QuarkApiException>()
          .having((e) => e.message, 'message', contains('游客下载大小上限'))),
    );
  });

  testWidgets('详情页列出文件并展示直链', (tester) async {
    final api = QuarkApi(
      dio: dioWith(FakeAdapter((options) {
        final path = options.uri.path;
        if (path.contains('sharepage/token')) {
          return jsonBody({
            'status': 200,
            'data': {'stoken': 'ST-1', 'title': '测试分享'},
          });
        }
        if (path.contains('sharepage/detail')) {
          return jsonBody({
            'status': 200,
            'data': {
              'list': [
                {
                  'fid': 'f1',
                  'file_name': '视频.mp4',
                  'size': 2048,
                  'dir': false,
                  'share_fid_token': 't1',
                },
              ],
            },
          });
        }
        return jsonBody({
          'status': 200,
          'code': 0,
          'data': [
            {
              'fid': 'f1',
              'file_name': '视频.mp4',
              'download_url': 'https://cdn.example.com/x',
              'size': 2048,
            }
          ],
        });
      })),
    );

    await tester.pumpWidget(MaterialApp(
      home: ShareDetailPage(
        platform: SharePlatform.quark,
        shareId: 'share1',
        provider: QuarkDriveProvider(api: api),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('测试分享'), findsAtLeastNWidgets(1));
    expect(find.text('视频.mp4'), findsOneWidget);

    await tester.tap(find.text('视频.mp4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('获取下载直链'));
    await tester.pumpAndSettle();

    expect(find.textContaining('https://cdn.example.com/x'), findsOneWidget);
  });

  test('字段类型不稳定时也能解析（时间戳是 int、dir 是 0/1）', () async {
    final api = QuarkApi(
      dio: dioWith(FakeAdapter((_) => jsonBody({
            'status': 200,
            'data': {
              'list': [
                {
                  'fid': 'f1',
                  'file_name': '音频.flac',
                  'size': 50446441,
                  'dir': 0,
                  'share_fid_token': 't1',
                  'updated_at': 1794633678507,
                },
                {
                  'fid': 'd1',
                  'file_name': '文件夹',
                  'dir': 1,
                  'share_fid_token': 'td',
                },
              ],
            },
          }))),
    );

    final files = await api.getShareFiles(shareId: 's', stoken: 't');
    expect(files, hasLength(2));
    expect(files[0].updatedAt, '1794633678507');
    expect(files[0].isDir, isFalse);
    expect(files[1].isDir, isTrue);
  });
}
