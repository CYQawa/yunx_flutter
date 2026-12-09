import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/download/download_storage.dart';
import 'package:yunx/data/download/gopeed_engine.dart';
import 'package:yunx/data/settings/app_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('下载线程上限提升到 512，Gopeed payload 不截断', () {
    expect(AppSettings.maxDownloadThreads, 512);
    expect(AppSettings.downloadThreadOptions.last, 512);
    final payload = GopeedEngine.taskPayload(
      url: 'https://example.com/a.bin',
      fileName: 'a.bin',
      downloadDir: '/tmp/work',
      headers: const {},
      chunks: 512,
    );
    final opts = payload['opts'] as Map<String, Object?>;
    final extra = opts['extra'] as Map<String, Object?>;
    expect(extra['connections'], 512);
  });

  test('忽略 SSL 证书开关会传给 Gopeed 下载任务', () {
    final normal = GopeedEngine.taskPayload(
      url: 'https://example.com/a.bin',
      fileName: 'a.bin',
      downloadDir: '/tmp/work',
      headers: const {},
    );
    expect((normal['req'] as Map)['skipVerifyCert'], isNull);

    final insecure = GopeedEngine.taskPayload(
      url: 'https://example.com/a.bin',
      fileName: 'a.bin',
      downloadDir: '/tmp/work',
      headers: const {},
      skipVerifyCert: true,
    );
    expect((insecure['req'] as Map)['skipVerifyCert'], isTrue);
  });

  test('下载目录写入设置并可恢复默认', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();

    await settings.setDownloadDirectory('content://tree/one', '我的下载');
    expect(settings.downloadDirectoryUri, 'content://tree/one');
    expect(settings.downloadDirectoryName, '我的下载');
    expect(settings.hasCustomDownloadDirectory, isTrue);

    final reloaded = AppSettings(db);
    await reloaded.load();
    expect(reloaded.downloadDirectoryUri, 'content://tree/one');
    expect(reloaded.downloadDirectoryName, '我的下载');

    await reloaded.clearDownloadDirectory();
    expect(reloaded.downloadDirectoryUri, isEmpty);
    expect(reloaded.downloadDirectoryName, 'Download');
    expect(reloaded.hasCustomDownloadDirectory, isFalse);
  });

  test('下载存储向原生传递自定义目录并解析目录选择结果', () async {
    const channel = MethodChannel('yunx/download_storage');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'pickDirectory') {
            return {'uri': 'content://tree/two', 'name': '自定义目录'};
          }
          if (call.method == 'installApk') {
            return 'permission_required';
          }
          return {'uri': 'content://downloads/1', 'fileName': '文件.bin'};
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    const storage = DownloadStorage();
    final saved = await storage.save(
      path: '/tmp/文件.bin',
      fileName: '文件.bin',
      mimeType: 'application/octet-stream',
      treeUri: 'content://tree/two',
    );
    expect(saved.uri, 'content://downloads/1');
    expect(calls.first.arguments['treeUri'], 'content://tree/two');

    final directory = await storage.pickDirectory();
    expect(directory?.uri, 'content://tree/two');
    expect(directory?.name, '自定义目录');
    expect(calls.last.method, 'pickDirectory');

    final install = await storage.installApk(
      uri: 'content://downloads/1',
      fileName: '更新.apk',
      taskId: 7,
    );
    expect(install, ApkInstallResult.permissionRequired);
    expect(calls.last.method, 'installApk');
    expect(calls.last.arguments['taskId'], 7);
  });

  test('安装 APK 的结果状态映射完整', () async {
    const channel = MethodChannel('yunx/download_storage');
    var status = 'not_found';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'installApk') return status;
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    const storage = DownloadStorage();
    expect(
      await storage.installApk(fileName: '更新.apk'),
      ApkInstallResult.notFound,
    );
    status = 'ok';
    expect(
      await storage.installApk(fileName: '更新.apk'),
      ApkInstallResult.opened,
    );
  });

  test('Windows 桌面保存会复制到自定义目录并自动避开重名', () async {
    final temp = await Directory.systemTemp.createTemp('yunx-download-test-');
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });
    final source = File(p.join(temp.path, 'source.bin'));
    await source.writeAsBytes([1, 2, 3, 4]);
    final target = Directory(p.join(temp.path, '我的下载'));

    const storage = DownloadStorage(desktopOverride: true);
    expect(storage.usesLocalFiles, isTrue);

    final first = await storage.save(
      path: source.path,
      fileName: '资料/文件.bin',
      mimeType: 'application/octet-stream',
      treeUri: target.path,
    );
    expect(File(first.uri).existsSync(), isTrue);
    expect(p.basename(first.uri), '文件.bin');
    expect(first.uri, contains(p.join('我的下载', '资料')));

    final second = await storage.save(
      path: source.path,
      fileName: '资料/文件.bin',
      mimeType: 'application/octet-stream',
      treeUri: target.path,
    );
    expect(File(second.uri).existsSync(), isTrue);
    expect(p.basename(second.uri), isNot(p.basename(first.uri)));
  });
}
