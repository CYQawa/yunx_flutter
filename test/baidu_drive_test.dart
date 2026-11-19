/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/cloud/baidu_drive_provider.dart';
import 'package:yunx/data/network/baidu_api.dart';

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

String _formValue(RequestOptions options, String key) {
  final data = '${options.data ?? ''}';
  final uri = Uri.splitQueryString(data);
  return uri[key] ?? '';
}

Account _account() => Account(
      id: 'baidu:1',
      platform: 'baidu',
      nickname: '百度用户',
      remark: '',
      isPrimary: true,
      kind: CredentialKind.cookie,
      credential: const {'cookie': 'BDUSS=bdu; STOKEN=st'},
      status: AccountStatus.active,
      updatedAt: DateTime(2026),
    );

void main() {
  test('提取码验证与分享列表：sekey、root、目录 path', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/share/verify') {
        expect(options.uri.queryParameters['surl'], 's1');
        expect(_formValue(options, 'pwd'), 'a1B2');
        return _json({'errno': 0, 'randsk': 'SEKEY'});
      }
      if (options.uri.path == '/rest/2.0/xpan/share') {
        expect(options.uri.queryParameters['shorturl'], 's1');
        expect(options.uri.queryParameters['sekey'], 'SEKEY');
        expect(options.uri.queryParameters['root'], '1');
        expect(options.uri.queryParameters['dir'], '/');
        return _json({
          'errno': 0,
          'title': '百度分享',
          'share_id': '123',
          'uk': '456',
          'list': [
            {
              'isdir': '1',
              'path': '/目录',
              'server_filename': '目录',
              'size': 0,
            },
            {
              'isdir': '0',
              'path': '/目录/视频.mp4',
              'fs_id': '789',
              'server_filename': '视频.mp4',
              'size': 2048,
              'server_mtime': '1760000000',
            },
          ],
        });
      }
      return _json({'errno': 1});
    });
    final api = BaiduApi(dio: _dioWith(adapter));

    final sekey = await api.verifyShare(
      surl: 's1',
      pwd: 'a1B2',
      cookie: 'BDUSS=bdu',
    );
    expect(sekey, 'SEKEY');

    final list = await api.listShare(
      surl: 's1',
      sekey: sekey,
      dir: '/',
      cookie: 'BDUSS=bdu',
    );
    expect(list.title, '百度分享');
    expect(list.shareId, '123');
    expect(list.uk, '456');
    expect(list.files[0].isDir, isTrue);
    expect(list.files[0].fid, '/目录');
    expect(list.files[1].fid, '789');
    expect(list.files[1].size, 2048);
  });

  test('locatedownload 优先选 encrypt=0 的 https 候选', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/rest/2.0/pcs/file');
      expect(options.headers['User-Agent'], BaiduApi.uaNetdisk);
      return _json({
        'errno': 0,
        'urls': [
          {
            'url': 'https://d2-ant.baidu.com/encrypted',
            'encrypt': 1,
          },
          {
            'url': 'http://appall01.baidupcs.com/plain-http',
            'encrypt': 0,
          },
          {
            'url': 'https://appall02.baidupcs.com/plain-https',
            'encrypt': 0,
          },
        ],
      });
    });
    final api = BaiduApi(dio: _dioWith(adapter));

    final url = await api.locateDownload(
      path: '/目录/视频.mp4',
      cookie: 'BDUSS=bdu',
    );
    expect(url, 'https://appall02.baidupcs.com/plain-https');
  });

  test('个人盘 App 通道：MD5(BDUSS) bdstoken/设备号，路径字段', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/api/list') {
        expect(options.headers['User-Agent'], BaiduApi.uaApp);
        expect(options.uri.queryParameters['clienttype'], '1');
        expect(options.uri.queryParameters['version'], BaiduApi.appVersion);
        expect(
          options.uri.queryParameters['bdstoken'],
          md5.convert(utf8.encode('bdu')).toString(),
        );
        expect(options.uri.queryParameters['dir'], '/');
        return _json({
          'errno': 0,
          'list': [
            {
              'isdir': 1,
              'path': '/文件夹',
              'fs_id': '11',
              'server_filename': '文件夹',
              'size': 0,
            },
            {
              'isdir': 0,
              'path': '/文档.pdf',
              'fs_id': '12',
              'server_filename': '文档.pdf',
              'size': 4096,
            },
          ],
        });
      }
      return _json({'errno': 1});
    });
    final api = BaiduApi(dio: _dioWith(adapter));

    final files = await api.listCloudFiles(
      dir: '/',
      cookie: 'BDUSS=bdu; STOKEN=st',
    );
    expect(files, hasLength(2));
    expect(files[0].isDir, isTrue);
    expect(files[0].fidToken, '/文件夹');
    expect(files[1].name, '文档.pdf');
  });

  test('Provider：游客只能浏览；登录后转存→locate→清理', () async {
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/api/gettemplatevariable') {
        return _json({
          'errno': 0,
          'result': {'bdstoken': 'BT'},
        });
      }
      if (path == '/rest/2.0/xpan/share') {
        return _json({
          'errno': 0,
          'share_id': '123',
          'uk': '456',
          'list': [
            {
              'isdir': '0',
              'fs_id': '789',
              'path': '/视频.mp4',
              'server_filename': '视频.mp4',
              'size': 2048,
            },
          ],
        });
      }
      if (path == '/api/list') {
        return _json({'errno': 0, 'list': []});
      }
      if (path == '/api/create') {
        return _json({'errno': 0});
      }
      if (path == '/share/transfer') {
        expect(options.uri.queryParameters['shareid'], '123');
        expect(options.uri.queryParameters['from'], '456');
        return _json({
          'errno': 0,
          'extra': {
            'list': [
              {'to_fs_id': '900', 'to': '/YunX临时转存/视频.mp4'},
            ],
          },
        });
      }
      if (path == '/rest/2.0/pcs/file') {
        return _json({
          'errno': 0,
          'urls': [
            {
              'url': 'https://appall02.baidupcs.com/video',
              'encrypt': 0,
            },
          ],
        });
      }
      if (path == '/api/filemanager') {
        return _json({'errno': 0});
      }
      return _json({'errno': 1});
    });
    final provider = BaiduDriveProvider(api: BaiduApi(dio: _dioWith(adapter)));
    final account = _account();

    final session = await provider.createShareSession(shareId: 's1');
    final files = await provider.listShareFiles(
      session: session,
      dirFid: '/',
    );
    expect(files.single.name, '视频.mp4');

    await expectLater(
      provider.getShareDownloadLink(session: session, file: files.single),
      throwsA(isA<BaiduApiException>()),
    );

    final link = await provider.getShareDownloadLink(
      session: session,
      file: files.single,
      account: account,
    );
    expect(link.url, 'https://appall02.baidupcs.com/video');

    final cloud = await provider.listCloudFiles(account: account);
    expect(cloud, isEmpty);
  });
}
