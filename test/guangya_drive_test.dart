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
import 'package:yunx/data/cloud/guangya_drive_provider.dart';
import 'package:yunx/data/network/guangya_api.dart';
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
      id: 'guangya:1',
      platform: 'guangya',
      nickname: '光鸭用户',
      remark: '',
      isPrimary: true,
      kind: CredentialKind.token,
      credential: const {
        'accessToken': 'AT',
        'refreshToken': 'RT',
        'deviceId': 'dev',
        'deviceSign': 'wdi10.dev',
      },
      status: AccountStatus.active,
      updatedAt: DateTime(2026),
    );

void main() {
  test('分享：提取码换令牌、摘要、游标列表与直链', () async {
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path.endsWith('/get_share_access_token')) {
        expect(_body(options)['shareId'], 'share1');
        expect(_body(options)['code'], 'a1B2');
        return _json({
          'code': 0,
          'data': {'accessToken': 'SHARE-TOKEN'},
        });
      }
      if (path.endsWith('/get_share_summary')) {
        return _json({
          'code': 0,
          'data': {'title': '光鸭分享标题'},
        });
      }
      if (path.endsWith('/get_share_page_files_list')) {
        final body = _body(options);
        expect(body['accessToken'], 'SHARE-TOKEN');
        expect(body['parentId'], '');
        return _json({
          'code': 0,
          'data': {
            'list': [
              {
                'fileId': 'f1',
                'fileName': '视频.mp4',
                'fileSize': '2048',
                'resType': '1',
              },
              {
                'fileId': 'd1',
                'fileName': '文件夹',
                'resType': '2',
              },
            ],
            'cursor': '100',
            'hasMore': false,
          },
        });
      }
      if (path.endsWith('/get_share_download_url')) {
        expect(_body(options)['accessToken'], 'SHARE-TOKEN');
        return _json({
          'code': 0,
          'data': {'signedURL': 'https://cdn.example.com/gua'},
        });
      }
      return _json({'code': 404});
    });
    final provider = GuangYaDriveProvider(api: GuangYaApi(dio: _dioWith(adapter)));

    final session = await provider.createShareSession(
      shareId: 'share1',
      pwd: 'a1B2',
    );
    expect(session.stoken, 'SHARE-TOKEN');
    expect(session.title, '光鸭分享标题');

    final files = await provider.listShareFiles(
      session: session,
      dirFid: '',
    );
    expect(files, hasLength(2));
    expect(files[0].name, '视频.mp4');
    expect(files[0].size, 2048);
    expect(files[1].isDir, isTrue);

    final link = await provider.getShareDownloadLink(
      session: session,
      file: files[0],
    );
    expect(link.url, 'https://cdn.example.com/gua');
  });

  test('个人盘：列表、创建目录、下载直链', () async {
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path.endsWith('/file/get_file_list')) {
        expect(options.headers['Authorization'], 'Bearer AT');
        expect(options.headers['did'], 'dev');
        return _json({
          'code': 0,
          'data': {
            'list': [
              {
                'fileId': 'f1',
                'fileName': '文档.pdf',
                'fileSize': '4096',
                'resType': '1',
                'parentId': '',
              },
            ],
            'total': 1,
          },
        });
      }
      if (path.endsWith('/file/create_dir')) {
        final body = _body(options);
        expect(body['parentId'], '');
        expect(body['dirName'], '新建');
        return _json({
          'code': 0,
          'data': {'fileId': 'dir1'},
        });
      }
      if (path.endsWith('/get_res_download_url')) {
        return _json({
          'code': 0,
          'data': {'signedURL': 'https://cdn.example.com/pdf'},
        });
      }
      return _json({'code': 404});
    });
    final provider = GuangYaDriveProvider(api: GuangYaApi(dio: _dioWith(adapter)));
    final account = _account();

    final files = await provider.listCloudFiles(account: account);
    expect(files.single.name, '文档.pdf');
    expect(files.single.size, 4096);

    await provider.createFolder(
      account: account,
      parentFid: '',
      name: '新建',
    );

    final link = await provider.getCloudDownloadLink(
      account: account,
      file: files.single,
    );
    expect(link.url, 'https://cdn.example.com/pdf');
  });

  test('业务错误码 207 映射为「需登录转存」', () async {
    final api = GuangYaApi(
      dio: _dioWith(_FakeAdapter((_) => _json({'code': '207'}))),
    );
    expect(
      () => api.getShareDownloadUrl(
        file: const ShareFile(
          fid: 'f1',
          name: 'x',
          size: 1,
          isDir: false,
          fidToken: '',
          updatedAt: '',
        ),
        accessToken: 't',
      ),
      throwsA(isA<GuangYaShareRestrictedException>()),
    );
  });
}
