/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/cloud/baidu_drive_provider.dart';
import 'package:yunx/data/network/baidu_api.dart';
import 'package:yunx/data/network/baidu_upload.dart';
import 'package:yunx/data/upload/upload_io.dart';
import 'package:yunx/data/upload/upload_models.dart';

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

String? _header(RequestOptions options, String name) {
  for (final entry in options.headers.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) {
      return '${entry.value}';
    }
  }
  return null;
}

class _Fixture {
  const _Fixture(this.dir, this.source, this.progress);

  final Directory dir;
  final UploadSource source;
  final List<(UploadPhase, int)> progress;
}

_Fixture _fixture({String content = 'hello world'}) {
  final dir = Directory.systemTemp.createTempSync('yunx_baidu_upload_');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  final bytes = utf8.encode(content);
  final file = File('${dir.path}/hello world.bin')..writeAsBytesSync(bytes);
  return _Fixture(
    dir,
    UploadSource(
      path: file.path,
      name: 'hello world.bin',
      size: bytes.length,
      mimeType: 'application/octet-stream',
    ),
    [],
  );
}

UploadIo _io(_Fixture fixture) => UploadIo(
  source: fixture.source,
  cancelToken: UploadCancelToken(),
  onProgress: (phase, sent) => fixture.progress.add((phase, sent)),
);

Account _account({String cookie = 'BDUSS=bdu; STOKEN=st'}) => Account(
  id: 'baidu:1',
  platform: 'baidu',
  nickname: '百度用户',
  remark: '',
  isPrimary: true,
  kind: CredentialKind.cookie,
  credential: {'cookie': cookie},
  status: AccountStatus.active,
  updatedAt: DateTime(2026),
);

const String _md5 = '5eb63bbbe01eeed093cb22bb8f5acdc3';
const String _encodedPath = '%2F%E7%9B%AE%E5%BD%95%2Fhello+world.bin';
const String _encodedBlocks = '%5B%225eb63bbbe01eeed093cb22bb8f5acdc3%22%5D';

void main() {
  group('BaiduUploadPlan', () {
    test('4 MiB 分块与区间', () {
      expect(BaiduUploadPlan.blockCount(0), 1);
      expect(BaiduUploadPlan.blockRanges(0), [(0, 0)]);
      expect(BaiduUploadPlan.blockRanges(1), [(0, 1)]);
      expect(BaiduUploadPlan.blockRanges(4 * 1024 * 1024), [
        (0, 4 * 1024 * 1024),
      ]);
      expect(BaiduUploadPlan.blockRanges(4 * 1024 * 1024 + 1), [
        (0, 4 * 1024 * 1024),
        (4 * 1024 * 1024, 4 * 1024 * 1024 + 1),
      ]);
    });

    test('precreate 表单与 Java URLEncoder 一致', () {
      final body = BaiduUploadPlan.precreateBody(
        path: '/目录/hello world.bin',
        size: 11,
        blockMd5: [_md5],
        contentMd5: _md5,
        sliceMd5: _md5,
      );
      expect(
        body,
        'path=$_encodedPath'
        '&isdir=0&size=11&autoinit=1&rtype=0'
        '&block_list=$_encodedBlocks'
        '&content-md5=$_md5&slice-md5=$_md5',
      );
      expect(
        BaiduUploadPlan.commitBody(
          path: '/目录/hello world.bin',
          size: 11,
          uploadId: 'UP+1',
          blockMd5: [_md5],
          localMtime: 1700000000,
        ),
        contains(
          '&uploadid=UP%2B1&block_list=$_encodedBlocks&rtype=0'
          '&local_mtime=1700000000',
        ),
      );
      expect(
        BaiduUploadPlan.encodeComponent('测试 a/b~'),
        '%E6%B5%8B%E8%AF%95+a%2Fb%7E',
      );
    });

    test('params 字段顺序', () {
      expect(
        BaiduUploadPlan.params(bdstoken: 'TOKEN'),
        'channel=chunlei&web=1&app_id=250528&clienttype=0&bdstoken=TOKEN',
      );
    });

    test('上传节点只接受 https 的 pcs.baidu.com 并去重封顶', () {
      expect(
        BaiduUploadPlan.uploadServers({
          'servers': [
            {'server': 'https://d.pcs.baidu.com'},
            {'server': 'http://x.pcs.baidu.com'},
            {'server': 'https://evil.example.com'},
            {'server': 'https://a.pcs.baidu.com:8443/path'},
          ],
          'bak_servers': [
            {'server': 'https://b.pcs.baidu.com'},
            {'server': 'https://c.pcs.baidu.com'},
            {'server': 'https://d.pcs.baidu.com'},
          ],
        }),
        [
          'https://d.pcs.baidu.com',
          'https://a.pcs.baidu.com',
          'https://b.pcs.baidu.com',
        ],
      );
      expect(BaiduUploadPlan.uploadServers({'host': 'h.pcs.baidu.com'}), [
        'https://h.pcs.baidu.com',
      ]);
      expect(
        BaiduUploadPlan.uploadServers({
          'servers': [
            {'server': 'not a uri'},
          ],
        }),
        isEmpty,
      );
    });
  });

  test('provider 上传：用面包屑名称拼路径而不是 parentFid', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/api/gettemplatevariable') {
        return _json({
          'errno': 0,
          'result': {'bdstoken': 'BDTOKEN'},
        });
      }
      if (options.uri.path == '/api/precreate') {
        return _json({'errno': 0, 'return_type': 2});
      }
      return _json({'errno': 0});
    });
    final provider = BaiduDriveProvider(api: BaiduApi(dio: _dioWith(adapter)));
    final fixture = _fixture();

    await provider.uploadFile(
      account: _account(),
      parentFid: 'fid-must-not-be-path',
      parentPath: const ['目录', '子目录'],
      source: fixture.source,
      io: _io(fixture),
    );

    expect(provider.supportsUpload, isTrue);
    final precreate = adapter.requests
        .where((options) => options.uri.path == '/api/precreate')
        .single;
    expect(precreate.method, 'POST');
    expect(precreate.uri.queryParameters, {
      'channel': 'chunlei',
      'web': '1',
      'app_id': '250528',
      'clienttype': '0',
      'bdstoken': 'BDTOKEN',
    });
    expect(_header(precreate, 'Cookie'), 'BDUSS=bdu; STOKEN=st');
    expect(
      _header(precreate, 'User-Agent'),
      'netdisk;12.24.6;piano;android-android;16;JSbridge4.4.0;jointBridge;1.1.0',
    );
    expect(
      _header(precreate, 'Content-Type'),
      'application/x-www-form-urlencoded; charset=UTF-8',
    );

    final form = Uri.splitQueryString('${precreate.data}');
    expect(form['path'], '/目录/子目录/hello world.bin');
    expect(form['isdir'], '0');
    expect(form['size'], '11');
    expect(form['autoinit'], '1');
    expect(form['rtype'], '0');
    expect(form['block_list'], '["$_md5"]');
    expect(form['content-md5'], _md5);
    expect(form['slice-md5'], _md5);
    expect(fixture.progress.first, (UploadPhase.preparing, 0));
    expect(fixture.progress.last, (UploadPhase.finishing, 11));

    // 根目录：parentPath 为空 -> "/name"，仍不能使用 parentFid。
    final rootFixture = _fixture();
    await provider.uploadFile(
      account: _account(),
      parentFid: 'fid-must-not-be-path',
      parentPath: const [],
      source: rootFixture.source,
      io: _io(rootFixture),
    );
    final precreates = adapter.requests
        .where((options) => options.uri.path == '/api/precreate')
        .toList();
    expect(precreates, hasLength(2));
    expect(
      Uri.splitQueryString('${precreates.last.data}')['path'],
      '/hello world.bin',
    );
  });

  test('空文件与未登录在发请求前失败', () async {
    final provider = BaiduDriveProvider(api: BaiduApi());

    final emptyIo = UploadIo(
      source: const UploadSource(
        path: '/definitely/not/here',
        name: 'empty.bin',
        size: 0,
        mimeType: 'application/octet-stream',
      ),
      cancelToken: UploadCancelToken(),
      onProgress: (_, _) {},
    );
    await expectLater(
      provider.uploadFile(
        account: _account(),
        parentFid: 'fid',
        parentPath: const [],
        source: emptyIo.source,
        io: emptyIo,
      ),
      throwsA(
        isA<UploadException>().having(
          (error) => error.message,
          'message',
          '百度网盘不支持上传空文件',
        ),
      ),
    );

    final loginIo = UploadIo(
      source: const UploadSource(
        path: '/definitely/not/here',
        name: 'login.bin',
        size: 1,
        mimeType: 'application/octet-stream',
      ),
      cancelToken: UploadCancelToken(),
      onProgress: (_, _) {},
    );
    await expectLater(
      provider.uploadFile(
        account: _account(cookie: ''),
        parentFid: 'fid',
        parentPath: const [],
        source: loginIo.source,
        io: loginIo,
      ),
      throwsA(
        isA<UploadException>().having(
          (error) => error.message,
          'message',
          '百度网盘上传需要先登录',
        ),
      ),
    );
  });
}
