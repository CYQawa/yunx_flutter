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
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/cloud/quark_drive_provider.dart';
import 'package:yunx/data/network/quark_api.dart';
import 'package:yunx/data/network/share_platform.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/network/quark_models.dart';
import 'package:yunx/features/drive/cloud_drive_page.dart';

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

Map<String, dynamic> _body(RequestOptions options) {
  final data = options.data;
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return Map<String, dynamic>.from(data);
  if (data is String) return jsonDecode(data) as Map<String, dynamic>;
  return <String, dynamic>{};
}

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

Account _account() => Account(
      id: 'quark:1',
      platform: 'quark',
      nickname: '夸克用户',
      remark: '',
      isPrimary: true,
      kind: CredentialKind.cookie,
      credential: {'cookie': '__pus=a; __puus=b'},
      status: AccountStatus.active,
      updatedAt: DateTime(2026),
    );

void main() {
  test('个人网盘列表：字段映射 + 缩略图按域名带 Cookie', () async {
    final adapter = _FakeAdapter((options) {
      expect(options.uri.path, '/1/clouddrive/file/sort');
      expect(options.uri.queryParameters['pdir_fid'], '0');
      expect(options.headers['Cookie'], '__pus=a; __puus=b');
      return _json({
        'status': 200,
        'data': {
          'list': [
            {
              'fid': 'd1',
              'file_name': '文件夹',
              'dir': true,
              'pdir_fid': '0',
              'updated_at': 1760000000000,
            },
            {
              'fid': 'f1',
              'file_name': '图片.jpg',
              'dir': false,
              'size': 2048,
              'pdir_fid': '0',
              'updated_at': 1760000000000,
              'thumbnail':
                  'https://drive-pc.quark.cn/1/clouddrive/file/thumb?x=1',
            },
          ],
        },
      });
    });
    final api = QuarkApi(dio: _dioWith(adapter));

    final files = await api.listCloudFiles(
      cookie: '__pus=a; __puus=b',
    );

    expect(files, hasLength(2));
    expect(files[0].isDir, isTrue);
    expect(files[1].name, '图片.jpg');
    expect(files[1].size, 2048);
    expect(files[1].thumbnail, isNotNull);
    expect(files[1].thumbnail!.headers['Cookie'], '__pus=a; __puus=b');
  });

  test('新建文件夹 / 重命名 / 移动 / 删除请求体对齐原版', () async {
    final adapter = _FakeAdapter((options) {
      final body = _body(options);
      switch (options.uri.path) {
        case '/1/clouddrive/file':
          expect(body['pdir_fid'], '0');
          expect(body['file_name'], '新建');
          return _json({
            'status': 200,
            'data': {'fid': 'new-dir'},
          });
        case '/1/clouddrive/file/rename':
          expect(body['fid'], 'f1');
          expect(body['file_name'], '新名字');
          return _json({'status': 200, 'data': <String, dynamic>{}});
        case '/1/clouddrive/file/move':
          expect(body['action_type'], 1);
          expect(body['to_pdir_fid'], 'd2');
          expect(body['filelist'], ['f1']);
          return _json({
            'status': 200,
            'data': {'task_id': 'move-task'},
          });
        case '/1/clouddrive/file/delete':
          expect(body['action_type'], 2);
          expect(body['filelist'], ['f1']);
          return _json({
            'status': 200,
            'data': {'task_id': 'delete-task'},
          });
        default:
          return _json({'status': 404}, statusCode: 404);
      }
    });
    final api = QuarkApi(dio: _dioWith(adapter));

    expect(
      await api.createFolder(
        name: '新建',
        parentFid: '0',
        cookie: '__pus=a; __puus=b',
      ),
      'new-dir',
    );
    await api.renameFile(
      fid: 'f1',
      newName: '新名字',
      cookie: '__pus=a; __puus=b',
    );
    expect(
      await api.moveFiles(
        fids: ['f1'],
        toPdirFid: 'd2',
        cookie: '__pus=a; __puus=b',
      ),
      'move-task',
    );
    expect(
      await api.deleteFiles(
        fids: ['f1'],
        cookie: '__pus=a; __puus=b',
      ),
      'delete-task',
    );
  });

  test('个人网盘取直链与免转存分享取链', () async {
    final adapter = _FakeAdapter((options) {
      final body = _body(options);
      if (options.uri.path == '/1/clouddrive/file/download') {
        if (body['pwd_id'] == null) {
          expect(body['fids'], ['f1']);
        } else {
          expect(body['pwd_id'], 'share1');
          expect(body['stoken'], 'ST-1');
          expect(body['fids_token'], ['ft1']);
          expect(options.headers['Cookie'], '__pus=a; __puus=b');
        }
        return _json({
          'status': 200,
          'data': [
            {
              'fid': 'f1',
              'file_name': '视频.mp4',
              'download_url': 'https://cdn.example.com/x',
              'size': 2048,
            },
          ],
        });
      }
      return _json({'status': 404}, statusCode: 404);
    });
    final api = QuarkApi(dio: _dioWith(adapter));

    final cloud = await api.getCloudDownloadLink(
      fid: 'f1',
      cookie: '__pus=a; __puus=b',
    );
    expect(cloud.url, 'https://cdn.example.com/x');
    expect(cloud.fileName, '视频.mp4');

    final share = await api.getShareDownloadLinkWithoutSave(
      fid: 'f1',
      fidToken: 'ft1',
      shareId: 'share1',
      stoken: 'ST-1',
      cookie: '__pus=a; __puus=b',
    );
    expect(share.url, 'https://cdn.example.com/x');
  });

  test('创建分享轮询 task 拿 share_id，再查链接', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/1/clouddrive/share') {
        return _json({
          'status': 200,
          'data': {'task_id': 'share-task'},
        });
      }
      if (options.uri.path == '/1/clouddrive/task') {
        expect(options.uri.queryParameters['task_id'], 'share-task');
        return _json({
          'status': 200,
          'data': {'status': 2, 'share_id': 'share-1'},
        });
      }
      if (options.uri.path == '/1/clouddrive/share/password') {
        return _json({
          'status': 200,
          'data': {
            'share_url': 'https://pan.quark.cn/s/share-1',
            'passcode': 'a1B2',
            'pwd_id': 'share-1',
            'title': '视频.mp4',
            'expired_type': 1,
          },
        });
      }
      return _json({'status': 404}, statusCode: 404);
    });
    final api = QuarkApi(dio: _dioWith(adapter));

    final shareId = await api.createShare(
      fids: ['f1'],
      title: '视频.mp4',
      urlType: 2,
      passcode: 'a1B2',
      expiredType: 1,
      cookie: '__pus=a; __puus=b',
    );
    expect(shareId, 'share-1');
  });

  testWidgets('个人网盘页展示文件并能取直链', (tester) async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/1/clouddrive/file/sort') {
        return _json({
          'status': 200,
          'data': {
            'list': [
              {
                'fid': 'f1',
                'file_name': '视频.mp4',
                'dir': false,
                'size': 2048,
                'pdir_fid': '0',
                'updated_at': 1760000000000,
              },
              {
                'fid': 'd1',
                'file_name': '文件夹',
                'dir': true,
                'pdir_fid': '0',
              },
            ],
          },
        });
      }
      if (options.uri.path == '/1/clouddrive/file/download') {
        return _json({
          'status': 200,
          'data': [
            {
              'fid': 'f1',
              'file_name': '视频.mp4',
              'download_url': 'https://cdn.example.com/cloud',
              'size': 2048,
            },
          ],
        });
      }
      return _json({'status': 404}, statusCode: 404);
    });
    final provider = QuarkDriveProvider(api: QuarkApi(dio: _dioWith(adapter)));

    await tester.pumpWidget(
      MaterialApp(
        home: CloudDrivePage(
          provider: provider,
          account: _account(),
          platform: SharePlatform.quark,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('视频.mp4'), findsOneWidget);
    expect(find.text('文件夹'), findsAtLeastNWidgets(1));

    await tester.tap(find.text('视频.mp4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('获取下载直链'));
    await tester.pumpAndSettle();

    expect(find.textContaining('https://cdn.example.com/cloud'), findsOneWidget);
  });

  test('__puus 刷新成功后回写数据库，同实例不再重复刷新', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repo = AccountRepository(db);
    await repo.upsert(
      id: 'quark:1',
      platform: 'quark',
      nickname: '夸克用户',
      kind: CredentialKind.cookie,
      credential: const {'cookie': '__pus=a; __puus=OLD'},
    );
    final account = (await repo.byId('quark:1'))!;

    var configCalls = 0;
    final downloadCookies = <String?>[];
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/1/clouddrive/config') {
        configCalls++;
        expect(options.headers['Cookie'], '__pus=a');
        return _json(
          {'status': 200, 'data': <String, dynamic>{}},
          headers: {
            'set-cookie': ['__puus=NEW; Path=/; HttpOnly'],
          },
        );
      }
      if (options.uri.path == '/1/clouddrive/file/download') {
        downloadCookies.add(options.headers['Cookie'] as String?);
        return _json({
          'status': 200,
          'data': [
            {
              'fid': 'f1',
              'file_name': '视频.mp4',
              'download_url': 'https://cdn.example.com/x',
              'size': 1,
            },
          ],
        });
      }
      return _json({'status': 404}, statusCode: 404);
    });
    final provider = QuarkDriveProvider(
      api: QuarkApi(dio: _dioWith(adapter)),
      repository: repo,
    );
    const file = ShareFile(
      fid: 'f1',
      name: '视频.mp4',
      size: 1,
      isDir: false,
      fidToken: '',
      updatedAt: '',
    );

    await provider.getCloudDownloadLink(account: account, file: file);
    await provider.getCloudDownloadLink(account: account, file: file);

    expect(configCalls, 1);
    expect(downloadCookies, ['__pus=a; __puus=NEW', '__pus=a; __puus=NEW']);
    final stored = await repo.byId('quark:1');
    expect(stored!.credential['cookie'], '__pus=a; __puus=NEW');
  });
}
