/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/db/app_database.dart';
import '../../data/download/download_engine.dart';
import '../../data/download/download_foreground.dart';
import '../../data/download/download_http.dart';
import '../../data/download/download_manifest.dart';
import '../../data/download/download_models.dart';
import '../../data/download/download_repository.dart';
import '../../data/download/download_storage.dart';
import '../../data/download/hls_downloader.dart';
import '../../data/download/segment_planner.dart';

class DownloadController extends ChangeNotifier {
  DownloadController({
    required this.repository,
    DownloadEngine? engine,
    DownloadStorage? storage,
    DownloadForeground? foreground,
    Future<Directory> Function()? tempRoot,
  }) : engine = engine ?? DownloadEngine(),
       storage = storage ?? const DownloadStorage(),
       foreground = foreground ?? const DownloadForeground(),
       _tempRoot = tempRoot ?? _defaultTempRoot;

  final DownloadRepository repository;
  final DownloadEngine engine;
  final DownloadStorage storage;
  final DownloadForeground foreground;
  final Future<Directory> Function() _tempRoot;

  final List<DownloadTaskRow> _tasks = [];
  final Map<int, DownloadStats> _stats = {};
  final Map<int, _ActiveDownload> _active = {};
  Timer? _ticker;
  bool _started = false;
  bool _disposed = false;

  List<DownloadTaskRow> get tasks => List.unmodifiable(_tasks);
  Map<int, DownloadStats> get stats => Map.unmodifiable(_stats);
  int get activeCount => _active.length;

  static Future<Directory> _defaultTempRoot() async {
    final tmp = await getTemporaryDirectory();
    return Directory(p.join(tmp.path, 'downloads'));
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    await repository.markInterruptedAsPaused();
    if (_disposed) return;
    await _reloadTasks();
  }

  Future<void> reload() => _reloadTasks();

  Future<void> _reloadTasks() async {
    final rows = await repository.all();
    if (_disposed) return;
    _tasks
      ..clear()
      ..addAll(rows);
    _notify();
  }

  Future<DownloadTaskRow?> enqueue(DownloadRequest request) async {
    final root = await _tempRoot();
    final workDir = p.join(
      root.path,
      'task_${DateTime.now().microsecondsSinceEpoch}',
    );
    final id = await repository.insert(request, workDir: workDir);
    await _reloadTasks();
    final row = await repository.byId(id);
    if (row != null && !_disposed) {
      unawaited(_run(row));
    }
    return row;
  }

  Future<void> pause(int id) async {
    final active = _active.remove(id);
    active?.token.cancel();
    await repository.updateStatus(id, DownloadStatus.paused);
    await _reloadTasks();
    _stats.remove(id);
    _stopTickerIfIdle();
    _notify();
    await _maybeStopForeground();
  }

  Future<void> resume(int id) async {
    final row = await repository.byId(id);
    if (row == null || row.status == DownloadStatus.completed) return;
    if (_active.containsKey(id)) return;
    await repository.updateStatus(id, DownloadStatus.queued);
    await _reloadTasks();
    unawaited(_run(row));
  }

  Future<void> retry(int id) => resume(id);

  Future<void> remove(int id, {bool deleteLocal = false}) async {
    final active = _active.remove(id);
    active?.token.cancel();
    final row = await repository.byId(id);
    if (row == null) return;
    if (deleteLocal && row.status == DownloadStatus.completed) {
      await storage.delete(uri: row.saveUri);
    }
    await repository.delete(id);
    await _reloadTasks();
    try {
      if (row.workDir.isNotEmpty) {
        await Directory(row.workDir).delete(recursive: true);
      }
    } catch (_) {}
    _stats.remove(id);
    _stopTickerIfIdle();
    _notify();
    await _maybeStopForeground();
  }

  Future<void> pauseAll() async {
    for (final id in List<int>.from(_active.keys)) {
      await pause(id);
    }
  }

  Future<void> resumeAll() async {
    for (final row in List<DownloadTaskRow>.from(_tasks)) {
      if (row.status == DownloadStatus.paused ||
          row.status == DownloadStatus.failed) {
        await resume(row.id);
      }
    }
  }

  Future<void> removeAll({bool deleteLocal = false}) async {
    for (final row in List<DownloadTaskRow>.from(_tasks)) {
      await remove(row.id, deleteLocal: deleteLocal);
    }
  }

  Future<void> open(int id) async {
    final row = await repository.byId(id);
    if (row == null || row.saveUri.isEmpty) return;
    await storage.open(uri: row.saveUri, mimeType: row.mimeType);
  }

  Future<void> _run(DownloadTaskRow row) async {
    if (_active.containsKey(row.id) || _disposed) return;
    final token = DownloadCancelToken();
    _active[row.id] = _ActiveDownload(token);
    await repository.updateStatus(row.id, DownloadStatus.downloading);
    await _reloadTasks();
    await foreground.start();
    _ensureTicker();
    var lastBytes = 0;
    var lastTime = DateTime.now();
    var total = row.totalSize;
    final started = DateTime.now();

    void progress(int downloaded, int connections) {
      final now = DateTime.now();
      final seconds = now.difference(lastTime).inMilliseconds / 1000;
      final instant = seconds > 0 ? (downloaded - lastBytes) / seconds : 0.0;
      final previous = _stats[row.id]?.bytesPerSecond ?? 0;
      final speed = previous == 0 ? instant : previous * 0.7 + instant * 0.3;
      lastBytes = downloaded;
      lastTime = now;
      final remaining = total > downloaded ? total - downloaded : 0;
      _stats[row.id] = DownloadStats(
        bytesPerSecond: speed < 0 ? 0 : speed,
        eta: speed > 1 ? Duration(seconds: (remaining / speed).round()) : null,
        connections: connections,
        phase: DownloadPhase.downloading,
        downloadedBytes: downloaded,
        totalBytes: total,
      );
      _notify();
    }

    try {
      if (row.engine == 'hls') {
        _stats[row.id] = DownloadStats(
          phase: DownloadPhase.downloading,
          connections: 1,
          totalBytes: total,
        );
        _notify();
        final path = await HlsDownloader(http: DownloadHttpClient()).download(
          url: Uri.parse(row.finalUrl.isEmpty ? row.url : row.finalUrl),
          headers: _headers(row.headersJson),
          workDir: row.workDir,
          cancelToken: token,
          onProgress: (bytes, segments) {
            _stats[row.id] = DownloadStats(
              phase: DownloadPhase.downloading,
              connections: 1,
              downloadedBytes: bytes,
              totalBytes: 0,
            );
            _notify();
          },
        );
        final size = await File(path).length();
        final saved = await storage.save(
          path: path,
          fileName: row.fileName,
          mimeType: row.mimeType,
        );
        await repository.complete(
          row.id,
          saveUri: saved.uri,
          fileName: saved.fileName,
          downloaded: size,
          total: size,
          avgSpeed: _averageSpeed(started, size),
        );
        await _cleanupWorkDir(row);
        return;
      }
      final uri = Uri.parse(row.finalUrl.isEmpty ? row.url : row.finalUrl);
      final headers = _headers(row.headersJson);
      final probe = await engine.http.probe(
        uri,
        headers: headers,
        cancelToken: token,
      );
      total = probe.totalSize;
      await repository.updatePlan(
        row.id,
        finalUrl: probe.finalUrl,
        totalSize: probe.totalSize,
        chunkCount: SegmentPlanner.plan(
          probe.totalSize,
          connections: engine.maxConnections,
        ).length,
        mimeType: probe.mimeType,
        etag: probe.etag,
        lastModified: probe.lastModified,
      );
      _stats[row.id] = DownloadStats(
        phase: DownloadPhase.downloading,
        totalBytes: total,
      );
      _notify();
      final result = await engine.download(
        url: Uri.parse(probe.finalUrl),
        probe: probe,
        headers: headers,
        store: DownloadManifestStore(row.workDir),
        cancelToken: token,
        onProgress: progress,
      );
      if (token.isCancelled) return;
      final saved = await _save(row, result.filePath, probe.mimeType);
      final downloaded = total > 0
          ? total
          : await File(result.filePath).length();
      await repository.complete(
        row.id,
        saveUri: saved.uri,
        fileName: saved.fileName,
        downloaded: downloaded,
        total: total,
        avgSpeed: _averageSpeed(started, total),
      );
      await _cleanupWorkDir(row);
    } on DownloadException catch (error) {
      if (error.cancelled || token.isCancelled) {
        if (await repository.byId(row.id) != null) {
          await repository.updateStatus(row.id, DownloadStatus.paused);
        }
      } else {
        await repository.updateStatus(
          row.id,
          DownloadStatus.failed,
          error: error.message,
        );
      }
    } catch (error) {
      await repository.updateStatus(
        row.id,
        DownloadStatus.failed,
        error: '$error',
      );
    } finally {
      _active.remove(row.id);
      _stats.remove(row.id);
      await _reloadTasks();
      _stopTickerIfIdle();
      _notify();
      await _maybeStopForeground();
    }
  }

  void _ensureTicker() {
    if (_ticker != null || _disposed) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_active.isEmpty) return;
      _foregroundUpdate();
    });
  }

  void _stopTickerIfIdle() {
    if (_active.isNotEmpty) return;
    _ticker?.cancel();
    _ticker = null;
  }

  Future<SavedDownload> _save(
    DownloadTaskRow row,
    String path,
    String mimeType,
  ) async {
    return storage.save(path: path, fileName: row.fileName, mimeType: mimeType);
  }

  int _averageSpeed(DateTime started, int total) {
    final elapsed = DateTime.now().difference(started).inMilliseconds;
    if (elapsed <= 0) return 0;
    return (total * 1000 / elapsed).round();
  }

  Future<void> _cleanupWorkDir(DownloadTaskRow row) async {
    try {
      if (row.workDir.isNotEmpty) {
        await Directory(row.workDir).delete(recursive: true);
      }
    } catch (_) {}
  }

  Map<String, String> _headers(String raw) {
    try {
      final value = jsonDecode(raw);
      if (value is Map) {
        return {
          for (final entry in value.entries)
            if (entry.key is String && entry.value is String)
              entry.key as String: entry.value as String,
        };
      }
    } catch (_) {}
    return const {};
  }

  Future<void> _foregroundUpdate() async {
    final current = _active.keys.firstOrNull;
    if (current == null) return;
    final row = _tasks.where((e) => e.id == current).firstOrNull;
    final stat = _stats[current];
    if (row == null) return;
    final total = stat?.totalBytes ?? row.totalSize;
    final downloaded = stat?.downloadedBytes ?? 0;
    final progress = total > 0 ? (downloaded * 100 / total).round() : 0;
    final speed = _formatSpeed(stat?.bytesPerSecond ?? 0);
    await foreground.update(
      title: row.fileName,
      progress: progress.clamp(0, 100),
      text: total > 0
          ? '$speed · $progress%'
          : '$speed · ${_formatBytes(downloaded)}',
    );
  }

  Future<void> _maybeStopForeground() async {
    if (_active.isEmpty) await foreground.stop();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  static String _formatSpeed(double bytes) {
    if (bytes <= 0) return '0 B/s';
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB/s';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB/s';
    return '${bytes.toStringAsFixed(0)} B/s';
  }

  static String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '$bytes B';
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    for (final active in _active.values) {
      active.token.cancel();
    }
    _active.clear();
    unawaited(foreground.stop());
    engine.dispose();
    super.dispose();
  }
}

class DownloadScope extends InheritedNotifier<DownloadController> {
  const DownloadScope({
    super.key,
    required DownloadController controller,
    required super.child,
  }) : super(notifier: controller);

  static DownloadController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DownloadScope>()?.notifier;

  static DownloadController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(controller != null, 'DownloadScope not found');
    return controller!;
  }
}

class _ActiveDownload {
  _ActiveDownload(this.token);

  final DownloadCancelToken token;
}
