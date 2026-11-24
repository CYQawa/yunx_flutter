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
import '../../data/settings/app_settings.dart';

class DownloadController extends ChangeNotifier {
  DownloadController({
    required this.repository,
    DownloadEngine? engine,
    DownloadStorage? storage,
    DownloadForeground? foreground,
    Future<Directory> Function()? tempRoot,
    this.settings,
  }) : engine = engine ?? DownloadEngine(),
       storage = storage ?? const DownloadStorage(),
       foreground = foreground ?? const DownloadForeground(),
       _tempRoot = tempRoot ?? _defaultTempRoot;

  final DownloadRepository repository;
  final DownloadEngine engine;
  final DownloadStorage storage;
  final DownloadForeground foreground;
  final AppSettings? settings;
  final Future<Directory> Function() _tempRoot;

  final List<DownloadTaskRow> _tasks = [];
  final Map<int, DownloadStats> _stats = {};
  final Map<int, _ActiveDownload> _active = {};
  final Map<int, int> _latestBytes = {};
  final Map<int, int> _latestConnections = {};
  final Map<int, int> _lastSampleBytes = {};
  final Map<int, double> _sampledSpeed = {};
  final Set<int> _pausing = {};
  Timer? _ticker;
  DateTime _lastTick = DateTime.now();
  int _tickCount = 0;
  int _runCounter = 0;
  bool _started = false;
  bool _disposed = false;

  List<DownloadTaskRow> get tasks => List.unmodifiable(_tasks);
  Map<int, DownloadStats> get stats => Map.unmodifiable(_stats);
  int get activeCount => _active.length;
  bool isPausing(int id) => _pausing.contains(id);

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
    final active = _active[id];
    if (active == null) {
      await repository.updateStatus(id, DownloadStatus.paused);
      await _reloadTasks();
      _notify();
      await _maybeStopForeground();
      return;
    }
    if (active.pauseRequested) return;
    active.pauseRequested = true;
    _pausing.add(id);
    _notify();
    active.token.cancel();
    try {
      await active.done.future.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      // 引擎没能在 10 秒内退出时不阻塞用户；旧 run 仍会在后台收尾，
      // resume 会等它真正结束，避免并发切换状态。
      await repository.updateStatus(id, DownloadStatus.paused);
      _stats[id] = _stoppedStats(id);
      await _reloadTasks();
      _notify();
    }
    _pausing.remove(id);
    await _maybeStopForeground();
  }

  Future<void> resume(int id) async {
    final current = _active[id];
    if (current != null) {
      if (!current.pauseRequested) return;
      await current.done.future;
    }
    final row = await repository.byId(id);
    if (row == null || row.status == DownloadStatus.completed) return;
    if (_active.containsKey(id)) return;
    await repository.updateStatus(id, DownloadStatus.queued);
    await _reloadTasks();
    unawaited(_run(row));
  }

  Future<void> retry(int id) => resume(id);

  Future<void> remove(int id, {bool deleteLocal = false}) async {
    final active = _active[id];
    if (active != null) {
      active.removed = true;
      active.token.cancel();
      try {
        await active.done.future.timeout(const Duration(seconds: 10));
      } on TimeoutException {
        // 删除仍然继续，旧 run 的 finally 不会把已删除的行写回来。
      }
    }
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
    _active.remove(id);
    _stats.remove(id);
    _latestBytes.remove(id);
    _latestConnections.remove(id);
    _lastSampleBytes.remove(id);
    _sampledSpeed.remove(id);
    _pausing.remove(id);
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

  int _threadsFor(DownloadTaskRow row) {
    return settings?.downloadThreadsFor(row.platform) ??
        AppSettings.defaultDownloadThreads;
  }

  Future<void> _run(DownloadTaskRow row) async {
    if (_active.containsKey(row.id) || _disposed) return;
    final active = _ActiveDownload(++_runCounter);
    _active[row.id] = active;
    _pausing.remove(row.id);
    var total = row.totalSize;
    var latest = row.downloadedSize;
    var completed = false;
    final started = DateTime.now();
    _latestBytes[row.id] = latest;
    _latestConnections[row.id] = 0;
    _lastSampleBytes[row.id] = latest;
    _sampledSpeed[row.id] = 0;
    _lastTick = DateTime.now();
    _stats[row.id] = DownloadStats(
      downloadedBytes: latest,
      totalBytes: total,
      phase: DownloadPhase.probing,
    );
    await repository.updateStatus(row.id, DownloadStatus.downloading);
    await _reloadTasks();
    await foreground.start();
    _ensureTicker();
    _notify();

    void progress(int downloaded, int connections) {
      latest = downloaded;
      _latestBytes[row.id] = downloaded;
      _latestConnections[row.id] = connections;
      final stat = _stats[row.id];
      if (stat != null) {
        _stats[row.id] = stat.copyWith(
          downloadedBytes: downloaded,
          totalBytes: total,
          connections: connections,
          phase: DownloadPhase.downloading,
        );
      }
    }

    var failureMessage = '';
    try {
      if (row.engine == 'hls') {
        _stats[row.id] = DownloadStats(
          phase: DownloadPhase.downloading,
          connections: 1,
          totalBytes: total,
          downloadedBytes: latest,
        );
        final path = await HlsDownloader(http: DownloadHttpClient()).download(
          url: Uri.parse(row.finalUrl.isEmpty ? row.url : row.finalUrl),
          headers: _headers(row.headersJson),
          workDir: row.workDir,
          cancelToken: active.token,
          onProgress: (bytes, segments) {
            latest = bytes;
            _latestBytes[row.id] = bytes;
            _latestConnections[row.id] = 1;
          },
        );
        if (active.token.isCancelled) {
          throw const DownloadException('已取消', cancelled: true);
        }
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
        completed = true;
        await _cleanupWorkDir(row);
        return;
      }
      final uri = Uri.parse(row.finalUrl.isEmpty ? row.url : row.finalUrl);
      final headers = _headers(row.headersJson);
      final probe = await engine.http.probe(
        uri,
        headers: headers,
        cancelToken: active.token,
      );
      total = probe.totalSize;
      final threads = _threadsFor(row);
      final plan = SegmentPlanner.planAdaptive(
        probe.totalSize,
        connections: threads,
      );
      await repository.updatePlan(
        row.id,
        finalUrl: probe.finalUrl,
        totalSize: probe.totalSize,
        chunkCount: plan.segments.length,
        mimeType: probe.mimeType,
        etag: probe.etag,
        lastModified: probe.lastModified,
      );
      _stats[row.id] = DownloadStats(
        phase: DownloadPhase.downloading,
        totalBytes: total,
        downloadedBytes: latest,
        connections: 0,
      );
      _notify();
      final result = await engine.download(
        url: Uri.parse(probe.finalUrl),
        probe: probe,
        headers: headers,
        store: DownloadManifestStore(row.workDir),
        cancelToken: active.token,
        onProgress: progress,
        maxConnections: threads,
      );
      if (active.token.isCancelled) {
        throw const DownloadException('已取消', cancelled: true);
      }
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
      completed = true;
      await _cleanupWorkDir(row);
    } on DownloadException catch (error) {
      if (!active.removed && !active.pauseRequested) {
        failureMessage = error.cancelled ? '' : error.message;
      }
    } catch (error) {
      if (!active.removed && !active.pauseRequested) {
        failureMessage = '$error';
      }
    } finally {
      final bytes = _latestBytes[row.id] ?? latest;
      if (!active.removed && !completed) {
        final status = active.pauseRequested
            ? DownloadStatus.paused
            : DownloadStatus.failed;
        await repository.updateProgress(
          row.id,
          bytes,
          total > 0 ? total : row.totalSize,
        );
        await repository.updateStatus(row.id, status, error: failureMessage);
      }
      if (identical(_active[row.id], active)) {
        _active.remove(row.id);
      }
      _pausing.remove(row.id);
      if (completed || active.removed) {
        _stats.remove(row.id);
        _latestBytes.remove(row.id);
        _latestConnections.remove(row.id);
        _lastSampleBytes.remove(row.id);
        _sampledSpeed.remove(row.id);
      } else {
        _stats[row.id] = _stoppedStats(row.id);
      }
      await _reloadTasks();
      _stopTickerIfIdle();
      _notify();
      if (!active.done.isCompleted) active.done.complete();
      await _maybeStopForeground();
    }
  }

  DownloadStats _stoppedStats(int id) {
    final stat = _stats[id];
    return DownloadStats(
      bytesPerSecond: 0,
      connections: stat?.connections ?? 0,
      phase: stat?.phase ?? DownloadPhase.probing,
      downloadedBytes: _latestBytes[id] ?? stat?.downloadedBytes ?? 0,
      totalBytes: stat?.totalBytes ?? 0,
    );
  }

  void _ensureTicker() {
    if (_ticker != null || _disposed) return;
    _lastTick = DateTime.now();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _tick();
    });
  }

  void _tick() {
    if (_disposed || _active.isEmpty) return;
    final now = DateTime.now();
    final seconds = now.difference(_lastTick).inMilliseconds / 1000;
    _lastTick = now;
    _tickCount++;
    var changed = false;
    for (final id in _active.keys.toList()) {
      final stat = _stats[id];
      if (stat == null) continue;
      final bytes = _latestBytes[id] ?? stat.downloadedBytes;
      final previous = _lastSampleBytes[id] ?? bytes;
      final instant = seconds > 0 ? (bytes - previous) / seconds : 0.0;
      final oldSpeed = _sampledSpeed[id] ?? 0;
      var speed = oldSpeed == 0 ? instant : oldSpeed * 0.7 + instant * 0.3;
      if (speed < 0) speed = 0;
      _lastSampleBytes[id] = bytes;
      _sampledSpeed[id] = speed;
      final remaining = stat.totalBytes > bytes ? stat.totalBytes - bytes : 0;
      _stats[id] = DownloadStats(
        bytesPerSecond: speed,
        eta: speed > 1 ? Duration(seconds: (remaining / speed).round()) : null,
        connections: _latestConnections[id] ?? stat.connections,
        phase: DownloadPhase.downloading,
        downloadedBytes: bytes,
        totalBytes: stat.totalBytes,
      );
      changed = true;
      if (_tickCount % 2 == 0) {
        unawaited(repository.updateProgress(id, bytes, stat.totalBytes));
      }
    }
    if (changed && _tickCount.isEven) _notify();
    if (_tickCount.isEven) unawaited(_foregroundUpdate());
  }

  void _stopTickerIfIdle() {
    if (_active.isNotEmpty) return;
    _ticker?.cancel();
    _ticker = null;
    _tickCount = 0;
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
  _ActiveDownload(this.runId);

  final int runId;
  final DownloadCancelToken token = DownloadCancelToken();
  final Completer<void> done = Completer<void>();
  bool pauseRequested = false;
  bool removed = false;
}
