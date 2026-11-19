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
import 'package:yunx/data/cloud/ilanzou_drive_provider.dart';
import 'package:yunx/data/network/ilanzou_api.dart';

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

ResponseBody _json(Object payload, {int statusCode = 200}) => ResponseBody.fromString(
      jsonEncode(payload),
      statusCode,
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
      id: 'ilanzou:1',
      platform: 'ilanzou',
      nickname: '优享用户',
      remark: '',
      isPrimary: true,
      kind: CredentialKind.token,
      credential: const {
        'appToken': 'APP',
        'uuid': 'uuid-12345678',
        'userId': '42',
        'account': 'a',
        'password': 'p',
      },
      status: AccountStatus.active,
      updatedAt: DateTime(2026),
    );

void main() {
  test('分享列表：shareId/uuid/devModel=Chrome，解析文件夹与文件', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/unproved/share/list');
      expect(options.uri.queryParameters['shareId'], 'share1');
      expect(options.uri.queryParameters['uuid'], 'uuid-12345678');
      expect(options.uri.queryParameters['devModel'], 'Chrome');
      expect(options.uri.queryParameters['extra'], '2');
      expect(options.uri.queryParameters['folderId'], '123');
      return _json({
        'code': 200,
        'list': [
          {
            'fileType': 2,
            'folderId': 456,
            'folderName': '子目录',
          },
          {
            'fileType': 1,
            'fileId': 789,
            'fileName': '文件.zip',
            'fileSize': 2,
          },
        ],
        'totalPage': 1,
      });
    });
    final api = ILanzouApi(dio: _dioWith(adapter));

    final files = await api.shareList(
      shareId: 'share1',
      folderId: '123',
      uuid: 'uuid-12345678',
    );
    expect(files, hasLength(2));
    expect(files[0].fid, 'd:456');
    expect(files[0].isDir, isTrue);
    expect(files[1].fid, 'f:789');
    expect(files[1].size, 2048);
  });

  test('分享取链：302 Location 解析为绝对地址', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/unproved/file/redirect');
      expect(options.uri.queryParameters['shareId'], 'share1');
      expect(options.uri.queryParameters['enable'], '1');
      expect(options.uri.queryParameters['downloadId'], isNotEmpty);
      expect(options.uri.queryParameters['auth'], isNotEmpty);
      return ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': ['/cdn/file.zip'],
        },
      );
    });
    final api = ILanzouApi(dio: _dioWith(adapter));

    final link = await api.shareDownload(
      shareId: 'share1',
      fileId: '789',
      userId: '',
      uuid: 'uuid-12345678',
    );
    expect(link.url, 'https://apix.ilanzou.com/cdn/file.zip');
  });

  test('个人盘列表：appToken/folderId 与 d:/f: 前缀', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/proved/record/file/list');
      expect(options.uri.queryParameters['appToken'], 'APP');
      expect(options.uri.queryParameters['folderId'], '0');
      return _json({
        'code': 200,
        'list': [
          {
            'fileType': 2,
            'folderId': 1,
            'folderName': '目录',
          },
          {
            'fileType': 1,
            'fileId': 2,
            'fileName': 'a.txt',
            'fileSize': 1,
          },
        ],
        'totalPage': 1,
      });
    });
    final api = ILanzouApi(dio: _dioWith(adapter));

    final files = await api.listFiles(
      appToken: 'APP',
      uuid: 'uuid-12345678',
      folderId: '0',
    );
    expect(files[0].fid, 'd:1');
    expect(files[1].fid, 'f:2');
  });

  test('个人盘建目录与重命名请求体', () async {
    final adapter = _FakeAdapter((options) {
      final body = _body(options);
      switch (options.uri.path) {
        case '/proved/file/folder/save':
          expect(body['folderId'], '0');
          expect(body['folderName'], '新目录');
          return _json({
            'code': 200,
            'list': [
              {'id': '99'},
            ],
          });
        case '/proved/file/folder/edit':
          expect(body['folderId'], '99');
          expect(body['folderName'], '改名');
          return _json({'code': 200});
        case '/proved/file/edit':
          expect(body['fileId'], '2');
          expect(body['fileName'], 'b.txt');
          return _json({'code': 200});
        default:
          return _json({'code': 404});
      }
    });
    final api = ILanzouApi(dio: _dioWith(adapter));

    expect(
      await api.createDir(
        appToken: 'APP',
        uuid: 'uuid-12345678',
        parentId: '0',
        name: '新目录',
      ),
      '99',
    );
    await api.renameFolder(
      appToken: 'APP',
      uuid: 'uuid-12345678',
      folderId: '99',
      newName: '改名',
    );
    await api.renameFile(
      appToken: 'APP',
      uuid: 'uuid-12345678',
      fileId: '2',
      newName: 'b.txt',
    );
  });

  test('Provider：分享会话/列表/直链与个人盘取链', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/unproved/share/list') {
        return _json({
          'code': 200,
          'list': [
            {
              'fileType': 1,
              'fileId': 5,
              'fileName': '视频.mp4',
              'fileSize': 3,
            },
          ],
          'totalPage': 1,
        });
      }
      if (options.uri.path == '/unproved/file/redirect' &&
          options.uri.queryParameters['shareId'] != null) {
        return ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['https://cdn.example.com/video'],
          },
        );
      }
      if (options.uri.path == '/proved/record/file/list') {
        return _json({
          'code': 200,
          'list': [
            {
              'fileType': 1,
              'fileId': 6,
              'fileName': '文档.pdf',
              'fileSize': 1,
            },
          ],
          'totalPage': 1,
        });
      }
      if (options.uri.path == '/unproved/file/redirect' &&
          options.uri.queryParameters['shareId'] == null) {
        return ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['https://cdn.example.com/doc'],
          },
        );
      }
      return _json({'code': 404});
    });
    final provider = ILanzouDriveProvider(api: ILanzouApi(dio: _dioWith(adapter)));
    final account = _account();

    final session = await provider.createShareSession(shareId: 'share1');
    final files = await provider.listShareFiles(
      session: session,
      dirFid: '0',
      account: account,
    );
    expect(files.single.name, '视频.mp4');
    final link = await provider.getShareDownloadLink(
      session: session,
      file: files.single,
      account: account,
    );
    expect(link.url, 'https://cdn.example.com/video');

    final cloud = await provider.listCloudFiles(account: account);
    expect(cloud.single.name, '文档.pdf');
    final cloudLink = await provider.getCloudDownloadLink(
      account: account,
      file: cloud.single,
    );
    expect(cloudLink.url, isNotEmpty);
  });
}
