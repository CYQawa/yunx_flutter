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
import 'package:yunx/data/cloud/c139_drive_provider.dart';
import 'package:yunx/data/network/aes_ecb.dart';
import 'package:yunx/data/network/c139_api.dart';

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

ResponseBody _plain(Object payload) => ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

ResponseBody _encrypted(Object payload) => ResponseBody.fromString(
      AesEcb.encryptCbcBase64(
        jsonEncode(payload),
        C139Api.shareAesKey,
      ),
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

Map<String, dynamic> _requestJson(RequestOptions options) {
  final text = '${options.data ?? ''}';
  final json = jsonDecode(
    AesEcb.decryptCbcBase64(text, C139Api.shareAesKey),
  );
  return json as Map<String, dynamic>;
}

Account _account() {
  final auth = base64.encode(utf8.encode('pc:13800138000:token'));
  final encrypted = base64.encode(utf8.encode('13800138000'));
  return Account(
    id: 'c139:1',
    platform: 'c139',
    nickname: '139用户',
    remark: '',
    isPrimary: true,
    kind: CredentialKind.cookie,
    credential: {
      'cookie': 'authorization=Basic $auth; '
          'ORCHES-I-ACCOUNT-ENCRYPT=$encrypted; skey=sk',
    },
    status: AccountStatus.active,
    updatedAt: DateTime(2026),
  );
}

void main() {
  test('分享标题/提取码/列表：请求 AES 加密、响应解密、caLst+coLst', () async {
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path.endsWith('/getOutLinkGeneral')) {
        final req = _requestJson(options)['getOutLinkGeneralReq'] as Map;
        expect(req['linkID'], 'link1');
        return _encrypted({
          'success': true,
          'resultCode': '0',
          'data': {
            'getOutLinkGeneralResp': {
              'outLinkGeneral': [
                {'lkName': '139 分享', 'passwd': 'a1B2'},
              ],
            },
          },
        });
      }
      if (path.endsWith('/getOutLinkInfoV6')) {
        final req = _requestJson(options)['getOutLinkInfoReq'] as Map;
        expect(req['pCaID'], 'root');
        expect(req['passwd'], '');
        expect(options.headers['hcy-cool-flag'], '1');
        return _encrypted({
          'success': true,
          'resultCode': '0',
          'data': {
            'caLst': [
              {'caID': 'd1', 'caName': '目录'},
            ],
            'coLst': [
              {'coID': 'f1', 'coName': '视频.mp4', 'coSize': 2048},
            ],
          },
        });
      }
      return _plain({'success': false});
    });
    final api = C139Api(dio: _dioWith(adapter));

    expect(await api.getOutLinkTitle('link1'), '139 分享');
    expect(await api.getOutLinkPassword('link1'), 'a1B2');

    final files = await api.getShareFiles(
      linkId: 'link1',
      pcaId: 'root',
      passwd: '',
    );
    expect(files, hasLength(2));
    expect(files[0].isDir, isTrue);
    expect(files[0].fid, 'd1');
    expect(files[1].fid, 'f1');
    expect(files[1].size, 2048);
  });

  test('分享直链：加密请求体、Authorization、mcloud-sign', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, endsWith('/dlFromOutLinkV3'));
      final req = _requestJson(options)['dlFromOutLinkReqV3'] as Map;
      expect(req['linkID'], 'link1');
      expect((req['coIDLst'] as Map)['item'], ['f1']);
      expect(options.headers['Authorization'], startsWith('Basic '));
      expect(options.headers['mcloud-sign'], isNotEmpty);
      return _encrypted({
        'success': true,
        'resultCode': '0',
        'data': {
          'redrUrl': 'https://cdn.example.com/139',
          'fileName': '视频.mp4',
          'coSize': 2048,
        },
      });
    });
    final api = C139Api(dio: _dioWith(adapter));

    final link = await api.getShareDownloadLink(
      coId: 'f1',
      linkId: 'link1',
      account: '13800138000',
      authorization: 'Basic abc',
    );
    expect(link.url, 'https://cdn.example.com/139');
    expect(link.fileName, '视频.mp4');
  });

  test('个人盘列表：mcloud-sign、分页游标、字段映射', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/hcy/file/list');
      expect(options.headers['Authorization'], startsWith('Basic '));
      final sign = '${options.headers['mcloud-sign']}';
      expect(sign.split(',').length, 3);
      expect(sign.split(',')[2], matches(RegExp(r'^[0-9A-F]{32}$')));
      final body = jsonDecode('${options.data}') as Map;
      expect(body['parentFileId'], '/');
      return _plain({
        'success': true,
        'code': '0000',
        'data': {
          'items': [
            {
              'fileId': 'd1',
              'name': '目录',
              'type': 'folder',
              'updatedAt': '2026-01-01',
            },
            {
              'fileId': 'f1',
              'name': '文档.pdf',
              'type': 'file',
              'size': 4096,
            },
          ],
          'nextPageCursor': null,
        },
      });
    });
    final api = C139Api(dio: _dioWith(adapter));

    final files = await api.listCloudFiles(
      parentFileId: '/',
      cookie: _account().cookie ?? '',
    );
    expect(files[0].isDir, isTrue);
    expect(files[1].fid, 'f1');
    expect(files[1].size, 4096);
  });

  test('Provider：游客可列分享但不能下载；登录后可下载', () async {
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path.endsWith('/getOutLinkGeneral')) {
        return _encrypted({
          'success': true,
          'resultCode': '0',
          'data': {
            'getOutLinkGeneralResp': {
              'outLinkGeneral': [
                {'lkName': '139 分享', 'passwd': 'a1B2'},
              ],
            },
          },
        });
      }
      if (path.endsWith('/getOutLinkInfoV6')) {
        return _encrypted({
          'success': true,
          'resultCode': '0',
          'data': {
            'caLst': [],
            'coLst': [
              {'coID': 'f1', 'coName': '视频.mp4', 'coSize': 2048},
            ],
          },
        });
      }
      if (path.endsWith('/dlFromOutLinkV3')) {
        return _encrypted({
          'success': true,
          'resultCode': '0',
          'data': {
            'redrUrl': 'https://cdn.example.com/139-video',
            'fileName': '视频.mp4',
          },
        });
      }
      return _plain({'success': false});
    });
    final provider = C139DriveProvider(api: C139Api(dio: _dioWith(adapter)));
    final account = _account();

    final session = await provider.createShareSession(shareId: 'link1');
    expect(session.title, '139 分享');
    final files = await provider.listShareFiles(
      session: session,
      dirFid: '0',
      account: account,
    );
    expect(files.single.name, '视频.mp4');

    await expectLater(
      provider.getShareDownloadLink(session: session, file: files.single),
      throwsA(isA<C139Exception>()),
    );

    final link = await provider.getShareDownloadLink(
      session: session,
      file: files.single,
      account: account,
    );
    expect(link.url, 'https://cdn.example.com/139-video');
  });
}
