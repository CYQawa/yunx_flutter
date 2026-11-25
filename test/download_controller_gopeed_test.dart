import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/download/download_foreground.dart';
import 'package:yunx/data/download/download_models.dart';
import 'package:yunx/data/download/download_repository.dart';
import 'package:yunx/data/download/download_storage.dart';
import 'package:yunx/data/download/gopeed_engine.dart';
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

class _DeletingStorage extends DownloadStorage {
  const _DeletingStorage();

  @override
  Future<SavedDownload> save({
    required String path,
    required String fileName,
    required String mimeType,
  }) async {
    final length = await File(path).length();
    expect(length, 4);
    await File(path).delete();
    return SavedDownload(uri: 'content://saved', fileName: fileName);
  }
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
      storage: const _DeletingStorage(),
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
}
