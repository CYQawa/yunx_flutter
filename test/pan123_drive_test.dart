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
import 'package:yunx/data/cloud/pan123_drive_provider.dart';
import 'package:yunx/data/network/pan123_api.dart';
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
    BaseOptions(responseType: ResponseType.plain, validateStatus: (_) => true),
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
  id: 'pan123:1',
  platform: 'pan123',
  nickname: '123用户',
  remark: '',
  isPrimary: true,
  kind: CredentialKind.token,
  credential: const {'accessToken': 'AT'},
  status: AccountStatus.active,
  updatedAt: DateTime(2026),
);

void main() {
  test('签名算法：固定时间戳的 auth-key 与独立 CRC32 结果一致', () {
    final api = Pan123Api();
    final (key, value) = api.makeSign('/b/api/file/list/new', timestamp: 0);
    // UTC 1970-01-01 16:00 → 197001011600 → 替换表 → crc32
    expect(key, '6b61bf1b');
    expect(value, startsWith('0-'));
    expect(value.split('-')[2], isNotEmpty);
    expect(api.loginUuid.length, 32);
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(api.loginUuid), isTrue);
  });

  test('分享列表：匿名参数与 InfoList/fidToken/缩略图解析', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/b/api/share/get');
      expect(options.headers['User-Agent'], Pan123Api.dartUserAgent);
      expect(options.uri.queryParameters['shareKey'], 'share1');
      expect(options.uri.queryParameters['ParentFileId'], '0');
      expect(options.uri.queryParameters['SharePwd'], 'a1B2');
      return _json({
        'code': 0,
        'data': {
          'InfoList': [
            {
              'FileId': 1,
              'FileName': '文件夹',
              'Type': 1,
              'ParentFileId': 0,
              'S3KeyFlag': '1816216065-0',
              'Etag': '',
              'StorageNode': '',
            },
            {
              'FileId': 2,
              'FileName': '视频.mp4',
              'Type': 0,
              'Size': 2048,
              'ParentFileId': 0,
              'S3KeyFlag': '1816216065-0',
              'Etag': 'etag',
              'StorageNode': 'node',
              'UpdateAt': '2026-01-02 03:04:05',
              'DownloadUrl':
                  'https://download-cdn.cjjd19.com/x?w=9&h=9&trade_key=old&x=1',
            },
          ],
          'Next': '-1',
        },
      });
    });
    final api = Pan123Api(dio: _dioWith(adapter));

    final (files, next) = await api.getShareFiles(
      shareKey: 'share1',
      sharePwd: 'a1B2',
      parentFileId: '0',
      next: '0',
      page: 1,
    );
    expect(next, isNull);
    expect(files[0].isDir, isTrue);
    expect(files[1].size, 2048);
    expect(files[1].fidToken, '1816216065-0|etag|node');
    expect(files[1].thumbnail!.url, contains('w=120'));
    expect(files[1].thumbnail!.url, contains('trade_key=123pan-thumbnail'));
    expect(files[1].thumbnail!.url, isNot(contains('w=9')));
  });

  test('分享取链遇到大文件响应不会读取整个文件', () async {
    final target = base64.encode(utf8.encode('https://cdn.example.com/big'));
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/b/api/share/download/info') {
        return _json({
          'code': 0,
          'data': {'DownloadURL': target},
        });
      }
      return ResponseBody(
        const Stream<Uint8List>.empty(),
        200,
        headers: {
          Headers.contentLengthHeader: ['104857600'],
        },
      );
    });
    final api = Pan123Api(dio: _dioWith(adapter));
    const file = ShareFile(
      fid: '2',
      name: '大文件.mp4',
      size: 104857600,
      isDir: false,
      fidToken: 'k|etag|n',
      updatedAt: '',
    );

    final link = await api
        .getShareDownloadLink(shareKey: 'share1', file: file, token: 'AT')
        .timeout(const Duration(seconds: 3));
    expect(link.url, 'https://cdn.example.com/big');
  });

  test('分享取链：登录签名头、android 平台、base64 下载地址', () async {
    final target = base64.encode(utf8.encode('https://cdn.example.com/x'));
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/b/api/share/download/info') {
        expect(options.headers['platform'], 'android');
        expect(options.headers['app-version'], '39');
        expect(options.headers['authorization'], 'Bearer AT');
        expect(options.headers['auth-key'], isNotEmpty);
        expect(options.headers['auth-value'], isNotEmpty);
        final body = _body(options);
        expect(body['ShareKey'], 'share1');
        expect(body['FileID'], 2);
        expect(body['Etag'], 'etag');
        return _json({
          'code': 0,
          'data': {'DownloadURL': target},
        });
      }
      // 跟随 CDN 检查：小 JSON 且无 redirect_url → 保持当前地址
      return ResponseBody.fromString('{}', 200);
    });
    final api = Pan123Api(dio: _dioWith(adapter));
    const file = ShareFile(
      fid: '2',
      name: '视频.mp4',
      size: 2048,
      isDir: false,
      fidToken: 'k|etag|n',
      updatedAt: '',
    );

    final link = await api.getShareDownloadLink(
      shareKey: 'share1',
      file: file,
      token: 'AT',
    );
    expect(link.url, 'https://cdn.example.com/x');
    expect(link.fileName, '视频.mp4');
  });

  test('个人盘：签名列表、取链、建目录/重命名/移动/删除请求体', () async {
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/b/api/file/list/new') {
        expect(options.headers['auth-key'], isNotEmpty);
        expect(options.uri.queryParameters['parentFileId'], '0');
        return _json({
          'code': 0,
          'data': {
            'InfoList': [
              {
                'FileId': 3,
                'FileName': '文档.pdf',
                'Type': 0,
                'Size': 4096,
                'S3KeyFlag': 'k',
                'Etag': 'e',
              },
            ],
            'Next': '-1',
          },
        });
      }
      if (path == '/api/file/download_info') {
        final body = _body(options);
        expect(body['fileId'], 3);
        expect(body['etag'], 'e');
        return _json({
          'code': 0,
          'data': {
            'DownloadUrl': base64.encode(
              utf8.encode('https://cdn.example.com/pdf'),
            ),
          },
        });
      }
      if (path == '/b/api/file/upload_request') {
        expect(_body(options)['type'], 1);
        return _json({
          'code': 0,
          'data': {
            'Info': {'FileId': 99},
          },
        });
      }
      if (path == '/b/api/file/rename') {
        expect(_body(options)['fileId'], 3);
        return _json({'code': 0});
      }
      if (path == '/b/api/file/mod_pid') {
        expect(_body(options)['parentFileId'], 99);
        return _json({'code': 0});
      }
      if (path == '/b/api/file/trash') {
        expect(_body(options)['event'], 'intoRecycle');
        return _json({'code': 0});
      }
      return ResponseBody.fromString('{}', 200);
    });
    final api = Pan123Api(dio: _dioWith(adapter));

    final files = await api.listCloudFiles(parentFileId: '0', token: 'AT');
    expect(files.single.name, '文档.pdf');
    final link = await api.getDownloadLink(file: files.single, token: 'AT');
    expect(link.url, 'https://cdn.example.com/pdf');

    final dir = await api.createDir(
      parentFileId: '0',
      name: '新目录',
      token: 'AT',
    );
    expect(dir, '99');
    await api.renameFile(file: files.single, newName: 'a.pdf', token: 'AT');
    await api.moveFiles(files: files, toParentFileId: '99', token: 'AT');
    await api.deleteFiles(files: files, token: 'AT');
  });

  test('Provider：游客可列分享但不能下载；登录后可下载', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/b/api/share/get') {
        return _json({
          'code': 0,
          'data': {
            'InfoList': [
              {
                'FileId': 2,
                'FileName': '视频.mp4',
                'Type': 0,
                'Size': 2048,
                'S3KeyFlag': 'k',
                'Etag': 'e',
              },
            ],
            'Next': '-1',
          },
        });
      }
      if (options.uri.path == '/b/api/share/download/info') {
        return _json({
          'code': 0,
          'data': {
            'DownloadURL': base64.encode(
              utf8.encode('https://cdn.example.com/video'),
            ),
          },
        });
      }
      return ResponseBody.fromString('{}', 200);
    });
    final provider = Pan123DriveProvider(
      api: Pan123Api(dio: _dioWith(adapter)),
    );

    final session = await provider.createShareSession(shareId: 's1', pwd: '');
    final files = await provider.listShareFiles(session: session, dirFid: '0');
    expect(files.single.name, '视频.mp4');

    await expectLater(
      provider.getShareDownloadLink(session: session, file: files.single),
      throwsA(isA<Pan123Exception>()),
    );

    final link = await provider.getShareDownloadLink(
      session: session,
      file: files.single,
      account: _account(),
    );
    expect(link.url, 'https://cdn.example.com/video');
  });

  test('创建分享：单文件标量 fileIdList、永久有效期、返回链接', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/b/api/share/create');
      final body = _body(options);
      expect(body['fileIdList'], 2);
      expect(body['expiration'], Pan123Api.expirationForever);
      expect(body['sharePwd'], 'a1B2');
      return _json({
        'code': 0,
        'data': {
          'ShareKey': 'share-key',
          'shareLinkList': {
            'list': ['https://www.123pan.com/s/share-key'],
          },
        },
      });
    });
    final api = Pan123Api(dio: _dioWith(adapter));
    final info = await api.createShare(
      files: const [
        ShareFile(
          fid: '2',
          name: '视频.mp4',
          size: 2048,
          isDir: false,
          fidToken: 'k|e|n',
          updatedAt: '',
        ),
      ],
      shareName: '视频.mp4',
      expiration: Pan123Api.expirationForever,
      sharePwd: 'a1B2',
      token: 'AT',
    );
    expect(info.shareUrl, 'https://www.123pan.com/s/share-key');
    expect(info.pwdId, 'share-key');
    expect(info.passcode, 'a1B2');
  });

  test('账号密码登录：请求体/请求头对齐 Kotlin，成功返回 token', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.toString(), Pan123Api.signInUrl);
      expect(options.method, 'POST');
      expect(options.headers['platform'], 'web');
      expect(options.headers['app-version'], Pan123Api.appVersionSignIn);
      expect(options.headers['loginuuid'], isNotEmpty);
      final body = _body(options);
      expect(body['passport'], '13800000000');
      expect(body['password'], ' secret ');
      expect(body['remember'], false);
      return _json({
        'code': 200,
        'message': 'ok',
        'data': {'token': 'eyJhbGciOiJIUzI1NiJ9.payload.sig'},
      });
    });
    final api = Pan123Api(dio: _dioWith(adapter));
    final result = await api.passwordLogin(
      account: ' 13800000000 ',
      password: ' secret ',
    );
    expect(result.isSuccess, isTrue);
    expect(result.token, 'eyJhbGciOiJIUzI1NiJ9.payload.sig');
  });

  test('账号密码登录：验证码提示改用网页登录，不暴露原始错误', () async {
    final adapter = _FakeAdapter(
      (_) => _json({'code': 400, 'message': '请完成滑块验证码后重试'}),
    );
    final api = Pan123Api(dio: _dioWith(adapter));
    final result = await api.passwordLogin(account: 'a', password: 'b');
    expect(result.isSuccess, isFalse);
    expect(result.message, contains('网页登录'));
    expect(result.message, isNot(contains('滑块验证码')));
  });
}
