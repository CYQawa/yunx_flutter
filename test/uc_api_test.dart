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
import 'package:yunx/data/cloud/uc_drive_provider.dart';
import 'package:yunx/data/network/quark_models.dart';
import 'package:yunx/data/network/uc_api.dart';
import 'package:yunx/data/network/uc_constants.dart';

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

ResponseBody _json(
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

void main() {
  test('分享 token 带 share_for_transfer，列表解析 detail_info.list', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path.endsWith('/sharepage/token')) {
        final body = _body(options);
        expect(body['pwd_id'], 'share1');
        expect(body['share_for_transfer'], true);
        return _json({
          'status': 200,
          'data': {'stoken': 'ST-1', 'title': 'UC 分享'},
        });
      }
      if (options.uri.path.endsWith('/transfer_share/detail')) {
        expect(options.headers['Origin'], 'https://fast.uc.cn');
        expect(options.headers['Cookie'], '__pus=a; __puus=b');
        return _json({
          'status': 200,
          'data': {
            'detail_info': {
              'list': [
                {
                  'fid': 'f1',
                  'file_name': '视频.mp4',
                  'size': 1024,
                  'dir': false,
                  'pdir_fid': '0',
                  'share_fid_token': 'ft1',
                  'updated_at': 1760000000000,
                },
              ],
            },
          },
        });
      }
      return _json({'status': 404}, statusCode: 404);
    });
    final api = UCApi(dio: _dioWith(adapter));

    final session = await api.getShareToken(
      'share1',
      null,
      cookie: '__pus=a; __puus=b',
    );
    expect(session.stoken, 'ST-1');

    final files = await api.listShareFiles(
      shareId: 'share1',
      stoken: 'ST-1',
      dirFid: '0',
      cookie: '__pus=a; __puus=b',
    );
    expect(files, hasLength(1));
    expect(files.single.name, '视频.mp4');
    expect(files.single.fidToken, 'ft1');
    expect(files.single.isDir, isFalse);
  });

  test('游客取链使用 uc-cloud-drive UA，并捕获 __pugs', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.headers['User-Agent'], UCConstants.guestUa);
      expect(options.headers['Sec-Ch-Ua'], UCConstants.guestSecChUa);
      expect(options.headers['Cookie'], isNull);
      final body = _body(options);
      expect(body['pwd_id'], 'share1');
      expect(body['fids_token'], ['ft1']);
      return _json(
        {
          'status': 200,
          'data': [
            {
              'fid': 'f1',
              'file_name': '视频.mp4',
              'download_url': 'https://cdn.example.com/uc',
              'size': 1024,
            },
          ],
        },
        headers: {
          'set-cookie': ['__pugs=GUEST; Path=/; HttpOnly'],
        },
      );
    });
    final api = UCApi(dio: _dioWith(adapter));

    final link = await api.getGuestShareDownloadLink(
      fid: 'f1',
      fidToken: 'ft1',
      stoken: 'ST-1',
      pwdId: 'share1',
    );
    expect(link.url, 'https://cdn.example.com/uc');
    expect(link.cookie, '__pugs=GUEST');
    expect(api.guestCookie, '__pugs=GUEST');
  });

  test('个人网盘列表与云盘取链', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path.endsWith('/file/sort')) {
        expect(options.uri.queryParameters['pdir_fid'], '0');
        expect(options.headers['Cookie'], '__pus=a; __puus=b');
        return _json({
          'status': 200,
          'data': {
            'list': [
              {
                'fid': 'f1',
                'file_name': '文档.pdf',
                'size': 4096,
                'dir': false,
                'pdir_fid': '0',
                'thumbnail': 'https://pc-api.uc.cn/thumb',
              },
            ],
          },
        });
      }
      if (options.uri.path.endsWith('/file/download')) {
        return _json({
          'status': 200,
          'data': [
            {
              'fid': 'f1',
              'file_name': '文档.pdf',
              'download_url': 'https://cdn.example.com/pdf',
              'size': 4096,
            },
          ],
        });
      }
      return _json({'status': 404}, statusCode: 404);
    });
    final api = UCApi(dio: _dioWith(adapter));

    final files = await api.listCloudFiles(cookie: '__pus=a; __puus=b');
    expect(files.single.name, '文档.pdf');
    expect(files.single.thumbnail!.headers['Cookie'], '__pus=a; __puus=b');

    final link = await api.getCloudDownloadLink(
      fid: 'f1',
      cookie: '__pus=a; __puus=b',
    );
    expect(link.url, 'https://cdn.example.com/pdf');
  });

  test('创建分享带 public_search，并轮询 share_id', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path.endsWith('/clouddrive/share')) {
        final body = _body(options);
        expect(body['url_type'], 2);
        expect(body['public_search'], 0);
        expect(body['passcode'], 'a1B2');
        return _json({
          'status': 200,
          'data': {'task_id': 't1'},
        });
      }
      if (options.uri.path.endsWith('/clouddrive/task')) {
        return _json({
          'status': 200,
          'data': {'status': 2, 'share_id': 'share-1'},
        });
      }
      return _json({'status': 404}, statusCode: 404);
    });
    final api = UCApi(dio: _dioWith(adapter));

    final id = await api.createShare(
      fids: ['f1'],
      title: '视频',
      urlType: 2,
      passcode: 'a1B2',
      expiredType: 1,
      cookie: '__pus=a; __puus=b',
    );
    expect(id, 'share-1');
  });

  test('UC provider：登录态视频优先用 preview 原画', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path.endsWith('/video_preview')) {
        return _json({
          'status': 200,
          'data': {
            'play_info': {
              'url': 'https://cdn.example.com/original.mp4',
              'size': 9999,
            },
          },
        });
      }
      return _json({'status': 404}, statusCode: 404);
    });
    final provider = UCDriveProvider(api: UCApi(dio: _dioWith(adapter)));
    final account = Account(
      id: 'uc:1',
      platform: 'uc',
      nickname: 'UC',
      remark: '',
      isPrimary: true,
      kind: CredentialKind.cookie,
      credential: const {'cookie': '__pus=a; __puus=b'},
      status: AccountStatus.active,
      updatedAt: DateTime(2026),
    );

    final link = await provider.getShareDownloadLink(
      session: const ShareSession(shareId: 's1', stoken: 'st', title: ''),
      file: const ShareFile(
        fid: 'f1',
        name: '视频.mp4',
        size: 100,
        isDir: false,
        fidToken: 'ft1',
        updatedAt: '',
      ),
      account: account,
    );
    expect(link.url, 'https://cdn.example.com/original.mp4');
    expect(link.size, 9999);
  });

  test('个人网盘取链：主通道 entry=ft 非 JSON 时回退云盘通道', () async {
    final calls = <String>[];
    final adapter = _FakeAdapter((options) {
      calls.add(options.uri.toString());
      if (options.uri.path.endsWith('/config')) {
        return _json({'status': 200, 'data': <String, dynamic>{}});
      }
      if (options.uri.path.endsWith('/file/download') &&
          options.uri.queryParameters['entry'] == 'ft') {
        expect(options.headers['User-Agent'], UCConstants.userAgent);
        expect(options.headers['Cookie'], '__pus=a; __puus=b');
        return ResponseBody.fromString(
          '<html>forbidden</html>',
          403,
          headers: {
            Headers.contentTypeHeader: [Headers.textPlainContentType],
          },
        );
      }
      if (options.uri.path.endsWith('/file/download')) {
        expect(options.uri.query, isEmpty);
        expect(options.headers['User-Agent'], UCConstants.cloudUa);
        return _json({
          'status': 200,
          'data': [
            {
              'fid': 'f1',
              'file_name': '文档.pdf',
              'download_url': 'https://cdn.example.com/fallback.pdf',
              'size': 4096,
            },
          ],
        });
      }
      return _json({'status': 404}, statusCode: 404);
    });
    final provider = UCDriveProvider(api: UCApi(dio: _dioWith(adapter)));
    addTearDown(provider.dispose);
    final account = Account(
      id: 'uc:1',
      platform: 'uc',
      nickname: 'UC',
      remark: '',
      isPrimary: true,
      kind: CredentialKind.cookie,
      credential: const {'cookie': '__pus=a; __puus=b'},
      status: AccountStatus.active,
      updatedAt: DateTime(2026),
    );

    final link = await provider.getCloudDownloadLink(
      account: account,
      file: const ShareFile(
        fid: 'f1',
        name: '文档.pdf',
        size: 4096,
        isDir: false,
        fidToken: '',
        updatedAt: '',
      ),
    );

    expect(link.url, 'https://cdn.example.com/fallback.pdf');
    expect(
      calls.where((uri) => uri.contains('/file/download')).toList(),
      hasLength(2),
    );
    expect(
      calls.firstWhere((uri) => uri.contains('/file/download')),
      contains('entry=ft'),
    );
  });

  test('个人网盘视频播放：解析 video_list 原画地址并识别 HLS', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, contains('/file/v2/play/project'));
      expect(options.headers['Cookie'], 'UC=1');
      final body = _body(options);
      expect(body['fid'], 'f1');
      expect(body['resolutions'], contains('4k'));
      return _json({
        'status': 200,
        'data': {
          'video_list': [
            {
              'video_info': {
                'url': 'https://vod.example.com/master.m3u8?token=x',
                'resolution': '4k',
                'format': 'm3u8',
              },
            },
          ],
        },
      });
    });
    final api = UCApi(dio: _dioWith(adapter));
    final link = await api.getPlayLink(fid: 'f1', cookie: 'UC=1');
    expect(link, isNotNull);
    expect(link!.url, 'https://vod.example.com/master.m3u8?token=x');
    expect(link.isHls, isTrue);
    expect(link.resolution, '4k');
  });
}
