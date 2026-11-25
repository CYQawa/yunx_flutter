/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import 'download_models.dart';

class DownloadRepository {
  DownloadRepository(this._db);

  final AppDatabase _db;

  AppDatabase get database => _db;

  Stream<List<DownloadTaskRow>> watchAll() {
    return (_db.select(
      _db.downloadTasks,
    )..orderBy([(t) => OrderingTerm.desc(t.createTime)])).watch();
  }

  Future<List<DownloadTaskRow>> all() {
    return (_db.select(
      _db.downloadTasks,
    )..orderBy([(t) => OrderingTerm.desc(t.createTime)])).get();
  }

  Future<DownloadTaskRow?> byId(int id) {
    return (_db.select(
      _db.downloadTasks,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<int> insert(DownloadRequest request, {required String workDir}) {
    return _db
        .into(_db.downloadTasks)
        .insert(
          DownloadTasksCompanion.insert(
            url: request.url,
            fileName: request.fileName,
            workDir: Value(workDir),
            headersJson: Value(jsonEncode(request.headers)),
            platform: Value(request.platform),
            engine: Value(request.isHls ? 'hls' : 'builtin'),
            accountId: Value(request.accountId),
            cleanupDirFid: Value(request.cleanupDirFid),
            createTime: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<void> updatePlan(
    int id, {
    required String finalUrl,
    required int totalSize,
    required int chunkCount,
    required String mimeType,
    required String etag,
    required String lastModified,
  }) {
    return (_db.update(_db.downloadTasks)..where((t) => t.id.equals(id))).write(
      DownloadTasksCompanion(
        finalUrl: Value(finalUrl),
        totalSize: Value(totalSize),
        chunkCount: Value(chunkCount),
        mimeType: Value(mimeType),
        etag: Value(etag),
        lastModified: Value(lastModified),
      ),
    );
  }

  Future<void> updateEngineTask(int id, String engineTaskId, {int? totalSize}) {
    return (_db.update(_db.downloadTasks)..where((t) => t.id.equals(id))).write(
      DownloadTasksCompanion(
        engineTaskId: Value(engineTaskId),
        totalSize: totalSize == null ? const Value.absent() : Value(totalSize),
      ),
    );
  }

  Future<void> updateProgress(int id, int downloaded, int total) {
    return (_db.update(_db.downloadTasks)..where((t) => t.id.equals(id))).write(
      DownloadTasksCompanion(
        downloadedSize: Value(downloaded),
        totalSize: Value(total),
      ),
    );
  }

  Future<void> updateStatus(
    int id,
    int status, {
    String? error,
    int? avgSpeed,
  }) {
    return (_db.update(_db.downloadTasks)..where((t) => t.id.equals(id))).write(
      DownloadTasksCompanion(
        status: Value(status),
        error: Value(error ?? ''),
        avgSpeed: avgSpeed == null ? const Value.absent() : Value(avgSpeed),
      ),
    );
  }

  Future<void> complete(
    int id, {
    required String saveUri,
    required String fileName,
    required int downloaded,
    required int total,
    required int avgSpeed,
  }) {
    return (_db.update(_db.downloadTasks)..where((t) => t.id.equals(id))).write(
      DownloadTasksCompanion(
        status: const Value(DownloadStatus.completed),
        saveUri: Value(saveUri),
        fileName: Value(fileName),
        downloadedSize: Value(downloaded),
        totalSize: Value(total),
        avgSpeed: Value(avgSpeed),
        completedAt: Value(DateTime.now().millisecondsSinceEpoch),
        error: const Value(''),
      ),
    );
  }

  Future<void> markInterruptedAsPaused() {
    return (_db.update(
      _db.downloadTasks,
    )..where((t) => t.status.isIn([0, DownloadStatus.downloading]))).write(
      const DownloadTasksCompanion(status: Value(DownloadStatus.paused)),
    );
  }

  Future<void> delete(int id) {
    return (_db.delete(_db.downloadTasks)..where((t) => t.id.equals(id))).go();
  }
}
