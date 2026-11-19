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
import 'package:yunx/data/cloud/lanzou_drive_provider.dart';
import 'package:yunx/data/network/lanzou_api.dart';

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

ResponseBody _html(String text) => ResponseBody.fromString(
      text,
      200,
      headers: {
        Headers.contentTypeHeader: ['text/html'],
      },
    );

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

const _singleHtml = '''
<html><head><title>测试文件 - 蓝奏云</title></head><body>
<div class="n">测试文件</div>
<a href="https://xxx.lanzoui.com/ajaxm.php?file=123">下载</a>
<script>
var filename = '测试文件';
var sign = 'SIGN';
var ajaxdata = 'AJAX';
data : {action:'downprocess',sign:'SIGN',signs:'AJAX',websignkey:'KEY',websign:'WEB'};
</script>
文件大小：1.5 M
</body></html>
''';

void main() {
  test('分享页解析：标题/文件 ID/展示大小/提取码标记', () async {
    final adapter = _FakeAdapter((_) => _html(_singleHtml));
    final api = LanzouApi(dio: _dioWith(adapter));

    final page = await api.resolveShare('https://www.lanzoui.com/s/abc', null);
    expect(page.title, '测试文件');
    expect(page.isFolder, isFalse);
    expect(page.fileId, '123');
    expect(page.singleFile, isNotNull);
    expect(page.singleFile!.name, '测试文件');
    expect(page.singleFile!.size, (1.5 * 1024 * 1024).toInt());
  });

  test('文件夹分享：分页参数与 filemoreajax 列表', () async {
    final folderHtml = '''
<html><head><title>合集 - 蓝奏云</title></head><body>
<div class="filemore">更多</div>
<script>
var lx = '1'; var fid = '999'; var t = 'T'; var k = 'K';
</script>
</body></html>
''';
    final adapter = _FakeAdapter((options) {
      if (options.method == 'GET') return _html(folderHtml);
      final body = options.data is Map ? options.data as Map : const {};
      if ('${body['pg'] ?? ''}' != '1') return _json({'zt': 2});
      return _json({
        'zt': 1,
        'text': [
          {
            'id': 'i123?sign=x',
            'name_all': '文件.zip',
            'size': '2 M',
            'time': '2026-01-01',
          },
        ],
      });
    });
    final api = LanzouApi(dio: _dioWith(adapter));

    final page = await api.resolveShare('https://www.lanzoux.com/s/folder', null);
    expect(page.isFolder, isTrue);
    expect(page.folderParams!.lx, '1');
    expect(page.folderParams!.fid, '999');
    final files = await api.listShareFolder(page, null, '0');
    expect(files.single.name, '文件.zip');
    expect(files.single.fid, 'i123');
    expect(files.single.fidToken, contains('i123?'));
    expect(files.single.size, 2 * 1024 * 1024);
  });

  test('个人盘：uid/vei、文件夹与文件列表', () async {
    final adapter = _FakeAdapter((options) {
      if (options.method == 'GET') {
        return _html(
          "url:'/doupload.php?uid=4133097', data:{ 'vei':'B1UHVFBWVQgFB1JWAFo=' }",
        );
      }
      final data = options.data is Map ? options.data as Map : const {};
      final task = '${data['task'] ?? ''}';
      if (task == '47') {
        return _json({
          'zt': 1,
          'text': [
            {'fol_id': '11', 'name': '目录', 'time': '2026'},
          ],
        });
      }
      if (task == '5') {
        if ('${data['pg'] ?? ''}' != '1') return _json({'zt': 1, 'text': []});
        return _json({
          'zt': 1,
          'text': [
            {'id': '22', 'name_all': '文件.zip', 'size': '3 M', 'time': '2026'},
          ],
        });
      }
      return _json({'zt': 1, 'text': []});
    });
    final api = LanzouApi(dio: _dioWith(adapter));

    final params = await api.fetchLoginParams('ylogin=1; phpdisk_info=x');
    expect(params.uid, '4133097');
    expect(params.vei, 'B1UHVFBWVQgFB1JWAFo=');

    final files = await api.listCloudFiles(
      cookie: 'ylogin=1; phpdisk_info=x',
      uid: params.uid,
      vei: params.vei,
      folderId: '-1',
    );
    expect(files, hasLength(2));
    expect(files[0].fid, 'd:11');
    expect(files[0].isDir, isTrue);
    expect(files[1].fid, 'f:22');
    expect(files[1].size, 3 * 1024 * 1024);
  });

  test('Provider：新建分享会话会尝试蓝奏域名并解析单文件', () async {
    final adapter = _FakeAdapter((options) {
      if (options.method == 'GET') return _html(_singleHtml);
      return _json({'zt': 1, 'text': []});
    });
    final provider = LanzouDriveProvider(api: LanzouApi(dio: _dioWith(adapter)));

    final session = await provider.createShareSession(shareId: 'abc');
    expect(session.title, '测试文件');
    final files = await provider.listShareFiles(
      session: session,
      dirFid: '0',
    );
    expect(files.single.name, '测试文件');
  });

  test('单文件分享取直链：ajax 参数、dom+url 拼装、HEAD 大小', () async {
    final adapter = _FakeAdapter((options) {
      if (options.method == 'GET') return _html(_singleHtml);
      if (options.method == 'POST') {
        expect(options.uri.path, '/ajaxm.php');
        final data = options.data is Map ? options.data as Map : const {};
        expect(data['action'], 'downprocess');
        expect(data['sign'], 'SIGN');
        return _json({
          'zt': 1,
          'dom': 'https://cdn.example.com',
          'url': 'abc123',
        });
      }
      if (options.method == 'HEAD') {
        return ResponseBody.fromString(
          '',
          200,
          headers: {
            Headers.contentLengthHeader: ['1024'],
            Headers.contentTypeHeader: ['application/octet-stream'],
          },
        );
      }
      return _json({'zt': 0});
    });
    final api = LanzouApi(dio: _dioWith(adapter));
    final page = await api.resolveShare('https://www.lanzoui.com/s/abc', null);
    final link = await api.getShareDownloadLink(page, page.singleFile!, null);
    expect(link.url, 'https://cdn.example.com/file/abc123');
    expect(link.size, 1024);
  });
}
