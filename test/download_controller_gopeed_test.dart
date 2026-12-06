import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/download/download_foreground.dart';
import 'package:yunx/data/download/download_models.dart';
import 'package:yunx/data/download/download_repository.dart';
import 'package:yunx/data/download/download_storage.dart';
import 'package:yunx/data/download/gopeed_engine.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/features/download/download_controller.dart';

class _FakeGopeed extends GopeedEngine {
  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<List<Map<String, dynamic>>> tasks() async => const [];

  @override
  Future<String> createTask({
    required String url,
    required String fileName,
    required String downloadDir,
    required Map<String, String> headers,
    int chunks = 8,
    bool skipVerifyCert = false,
  }) async {
    final dir = Directory(downloadDir);
    await dir.create(recursive: true);
    await File(p.join(dir.path, fileName)).writeAsBytes(const [1, 2, 3, 4]);
    return 'fake-task';
  }

  @override
  Future<GopeedTaskStatus> taskStatus(String id) async =>
      const GopeedTaskStatus(status: 'done', downloaded: 4, total: 4, speed: 0);

  @override
  Future<void> remove(String id) async {}
}

class _RunningGopeed extends _FakeGopeed {
  int statusCalls = 0;
  int? lastChunks;

  @override
  Future<String> createTask({
    required String url,
    required String fileName,
    required String downloadDir,
    required Map<String, String> headers,
    int chunks = 8,
    bool skipVerifyCert = false,
  }) {
    lastChunks = chunks;
    return super.createTask(
      url: url,
      fileName: fileName,
      downloadDir: downloadDir,
      headers: headers,
      chunks: chunks,
      skipVerifyCert: skipVerifyCert,
    );
  }

  @override
  Future<GopeedTaskStatus> taskStatus(String id) async {
    statusCalls++;
    if (statusCalls == 1) {
      return const GopeedTaskStatus(
        status: 'running',
        downloaded: 2,
        total: 4,
        speed: 1024,
      );
    }
    return const GopeedTaskStatus(
      status: 'done',
      downloaded: 4,
      total: 4,
      speed: 0,
    );
  }
}

class _ConfigGopeed extends _FakeGopeed {
  int? runtimeMax;
  int? appliedMax;

  @override
  Future<void> applyRuntimeConfig({required int maxRunning}) async {
    runtimeMax = maxRunning;
  }

  @override
  Future<int?> applyMaxRunning(int maxRunning) async {
    appliedMax = maxRunning;
    return maxRunning;
  }
}

class _DeletingStorage extends DownloadStorage {
  String? lastTreeUri;
  String? lastFileName;

  @override
  Future<SavedDownload> save({
    required String path,
    required String fileName,
    required String mimeType,
    String treeUri = '',
  }) async {
    lastTreeUri = treeUri;
    lastFileName = fileName;
    final length = await File(path).length();
    expect(length, 4);
    await File(path).delete();
    return SavedDownload(uri: 'content://saved', fileName: fileName);
  }
}

class _BlockingGopeed extends _FakeGopeed {
  int _next = 0;

  @override
  Future<String> createTask({
    required String url,
    required String fileName,
    required String downloadDir,
    required Map<String, String> headers,
    int chunks = 8,
    bool skipVerifyCert = false,
  }) async {
    return 'blocking-${_next++}';
  }

  @override
  Future<GopeedTaskStatus> taskStatus(String id) async =>
      const GopeedTaskStatus(
        status: 'running',
        downloaded: 1,
        total: 10,
        speed: 1,
      );
}

class _FakeForeground extends DownloadForeground {
  const _FakeForeground();

  @override
  Future<void> start() async {}

  @override
  Future<void> update({
    required String title,
    required int progress,
    required String text,
  }) async {}

  @override
  Future<void> stop() async {}
}

void main() {
  test('保存到下载目录前先取文件大小，避免源文件被删除后报错', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final temp = await Directory.systemTemp.createTemp('yunx-download-test');
    addTearDown(() => temp.delete(recursive: true));
    final repository = DownloadRepository(db);
    final controller = DownloadController(
      repository: repository,
      storage: _DeletingStorage(),
      foreground: const _FakeForeground(),
      gopeed: _FakeGopeed(),
      downloadRoot: () async => temp,
    );
    addTearDown(controller.dispose);
    await controller.start();

    final row = await controller.enqueue(
      const DownloadRequest(
        url: 'https://example.com/a.bin',
        fileName: 'a.bin',
      ),
    );
    expect(row, isNotNull);

    DownloadTaskRow? current;
    for (var i = 0; i < 80; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      current = await repository.byId(row!.id);
      if (current?.status == DownloadStatus.completed ||
          current?.status == DownloadStatus.failed) {
        break;
      }
    }
    expect(current?.status, DownloadStatus.completed);
    expect(current?.error ?? '', isEmpty);
    expect(current?.downloadedSize, 4);
  });

  test('下载线程设置会传给内核并显示在统计里', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final temp = await Directory.systemTemp.createTemp('yunx-thread-test');
    addTearDown(() => temp.delete(recursive: true));
    final repository = DownloadRepository(db);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setDownloadThreads(null, 512);
    final gopeed = _RunningGopeed();
    final controller = DownloadController(
      repository: repository,
      storage: _DeletingStorage(),
      foreground: const _FakeForeground(),
      gopeed: gopeed,
      settings: settings,
      downloadRoot: () async => temp,
    );
    addTearDown(controller.dispose);
    await controller.start();

    final row = await controller.enqueue(
      const DownloadRequest(
        url: 'https://example.com/b.bin',
        fileName: 'b.bin',
      ),
    );
    expect(row, isNotNull);
    // 任务会先进入排队/探测，再真正建内核任务；等线程数真正下发后再断言。
    for (var i = 0; i < 80 && gopeed.lastChunks != 512; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(gopeed.lastChunks, 512);
    expect(controller.stats[row!.id]?.connections, 512);

    DownloadTaskRow? current;
    for (var i = 0; i < 80; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      current = await repository.byId(row.id);
      if (current?.status == DownloadStatus.completed ||
          current?.status == DownloadStatus.failed) {
        break;
      }
    }
    expect(current?.status, DownloadStatus.completed);
  });

  test('自定义下载目录会传给保存层', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final temp = await Directory.systemTemp.createTemp('yunx-tree-test');
    addTearDown(() => temp.delete(recursive: true));
    final repository = DownloadRepository(db);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setDownloadDirectory('content://tree/downloads', '自定义下载');
    final storage = _DeletingStorage();
    final controller = DownloadController(
      repository: repository,
      storage: storage,
      foreground: const _FakeForeground(),
      gopeed: _FakeGopeed(),
      settings: settings,
      downloadRoot: () async => temp,
    );
    addTearDown(controller.dispose);
    await controller.start();

    final row = await controller.enqueue(
      const DownloadRequest(
        url: 'https://example.com/c.bin',
        fileName: 'c.bin',
      ),
    );
    expect(row, isNotNull);
    for (var i = 0; i < 80; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final current = await repository.byId(row!.id);
      if (current?.status == DownloadStatus.completed ||
          current?.status == DownloadStatus.failed) {
        break;
      }
    }
    expect(storage.lastTreeUri, 'content://tree/downloads');
  });

  test('并发任务设置会下发到内核并可即时调整', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final temp = await Directory.systemTemp.createTemp('yunx-max-running');
    addTearDown(() => temp.delete(recursive: true));
    final repository = DownloadRepository(db);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setDownloadThreads(null, 4);
    final gopeed = _ConfigGopeed();
    final controller = DownloadController(
      repository: repository,
      storage: _DeletingStorage(),
      foreground: const _FakeForeground(),
      gopeed: gopeed,
      settings: settings,
      downloadRoot: () async => temp,
    );
    addTearDown(controller.dispose);
    await controller.start();

    final row = await controller.enqueue(
      const DownloadRequest(
        url: 'https://example.com/d.bin',
        fileName: 'd.bin',
      ),
    );
    expect(row, isNotNull);
    expect(gopeed.runtimeMax, AppSettings.defaultMaxConcurrentDownloads);

    await settings.setMaxConcurrentDownloads(5);
    await controller.applyDownloadSettings();
    expect(gopeed.appliedMax, 5);
    for (var i = 0; i < 40 && controller.activeCount > 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  });
  test('文件夹任务按相对路径创建子目录，完成后保留相对路径', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final temp = await Directory.systemTemp.createTemp('yunx-folder-test');
    addTearDown(() => temp.delete(recursive: true));
    final repository = DownloadRepository(db);
    final storage = _DeletingStorage();
    final controller = DownloadController(
      repository: repository,
      storage: storage,
      foreground: const _FakeForeground(),
      gopeed: _FakeGopeed(),
      downloadRoot: () async => temp,
    );
    addTearDown(controller.dispose);
    await controller.start();

    final row = await controller.enqueue(
      const DownloadRequest(
        url: 'https://example.com/a.bin',
        fileName: '相册/2024/a.bin',
      ),
    );
    expect(row, isNotNull);
    DownloadTaskRow? current;
    for (var i = 0; i < 80; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      current = await repository.byId(row!.id);
      if (current?.status == DownloadStatus.completed ||
          current?.status == DownloadStatus.failed) {
        break;
      }
    }
    expect(current?.status, DownloadStatus.completed);
    expect(current?.fileName, '相册/2024/a.bin');
    expect(storage.lastFileName, '相册/2024/a.bin');
  });

  test('大量任务只同时运行设置页指定的数量', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final temp = await Directory.systemTemp.createTemp('yunx-limit-test');
    addTearDown(() => temp.delete(recursive: true));
    final repository = DownloadRepository(db);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setMaxConcurrentDownloads(2);
    final controller = DownloadController(
      repository: repository,
      storage: _DeletingStorage(),
      foreground: const _FakeForeground(),
      gopeed: _BlockingGopeed(),
      settings: settings,
      downloadRoot: () async => temp,
    );
    addTearDown(controller.dispose);
    await controller.start();

    for (var i = 0; i < 5; i++) {
      await controller.enqueue(
        DownloadRequest(url: 'https://example.com/$i.bin', fileName: 'f$i.bin'),
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(controller.activeCount, 2);
    expect((await repository.all()).length, 5);

    await controller.pauseAll();
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(controller.activeCount, 0);
  });
}
