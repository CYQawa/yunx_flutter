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
import '../../data/download/download_foreground.dart';
import '../../data/download/download_models.dart';
import '../../data/download/download_path_policy.dart';
import '../../data/download/download_repository.dart';
import '../../data/download/download_storage.dart';
import '../../data/download/gopeed_engine.dart';
import '../../data/log/app_log.dart';
import '../../data/network/network_tls.dart';
import '../../data/settings/app_settings.dart';

/// 下载任务编排层。实际分片、断点续传和 HTTP 请求全部交给 Gopeed 内核，
/// 这里只负责把 Gopeed 的任务状态同步到云析的数据库和 UI。
class DownloadController extends ChangeNotifier {
  DownloadController({
    required this.repository,
    DownloadStorage? storage,
    DownloadForeground? foreground,
    GopeedEngine? gopeed,
    this.settings,
    Future<Directory> Function()? downloadRoot,
  }) : storage = storage ?? const DownloadStorage(),
       foreground = foreground ?? const DownloadForeground(),
       gopeed = gopeed ?? GopeedEngine(),
       _downloadRoot = downloadRoot ?? _defaultDownloadRoot;

  final DownloadRepository repository;
  final DownloadStorage storage;
  final DownloadForeground foreground;
  final GopeedEngine gopeed;
  final AppSettings? settings;
  final Future<Directory> Function() _downloadRoot;

  final List<DownloadTaskRow> _tasks = [];
  final Map<int, DownloadStats> _stats = {};
  final Map<int, _GopeedActive> _active = {};
  final List<int> _pending = [];
  bool _pumping = false;
  Timer? _ticker;
  bool _started = false;
  bool _disposed = false;
  bool _engineReady = false;
  Future<void>? _engineStart;
  String? _engineError;
  Timer? _revealTimer;
  String? _revealPath;

  List<DownloadTaskRow> get tasks => List.unmodifiable(_tasks);
  Map<int, DownloadStats> get stats => Map.unmodifiable(_stats);
  int get activeCount => _active.length;
  String? get engineError => _engineError;

  /// 同时运行的任务上限，与设置页「同时下载任务数」一致。
  ///
  /// 文件夹批量下载可能一次加入几百上千个任务，不能给每个任务都起一条
  /// 500ms 轮询循环；这里按上限排队，完成一个再补一个。
  int get _maxActive =>
      (settings?.maxConcurrentDownloads ??
              AppSettings.defaultMaxConcurrentDownloads)
          .clamp(1, 8);

  static Future<Directory> _defaultDownloadRoot() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'gopeed_downloads'));
    await dir.create(recursive: true);
    return dir;
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    await repository.markInterruptedAsPaused();
    if (_disposed) return;
    await _reloadTasks();
  }

  /// 提前启动 Gopeed 内核，避免用户第一次点下载时等待内核冷启动。
  Future<void> warmUp() async {
    if (_disposed) return;
    try {
      await _ensureEngine();
    } catch (_) {
      // 首次真正入队时仍会再启动并给出明确错误。
    }
  }

  Future<void> _ensureEngine() async {
    if (_engineReady) return;
    if (_engineError != null) throw GopeedException(_engineError!);
    final running = _engineStart;
    if (running != null) {
      await running;
      if (_engineError != null) throw GopeedException(_engineError!);
      return;
    }
    final future = () async {
      try {
        await gopeed.start();
        _engineReady = true;
        try {
          await gopeed.applyRuntimeConfig(
            maxRunning:
                settings?.maxConcurrentDownloads ??
                AppSettings.defaultMaxConcurrentDownloads,
          );
        } catch (_) {
          // 配置下发失败不阻断下载；下一次 applyDownloadSettings 会重试。
        }
      } catch (error) {
        _engineError = '$error';
        rethrow;
      }
    }();
    _engineStart = future;
    try {
      await future;
    } finally {
      _engineStart = null;
    }
  }

  Future<void> reload() => _reloadTasks();

  /// 设置页修改下载选项后立即应用（并发上限、后台保活）。
  Future<void> applyDownloadSettings() async {
    if (settings?.keepDownloadWhenLocked == false) {
      try {
        await foreground.stop();
      } catch (_) {}
    } else if (_active.isNotEmpty) {
      await _safeForegroundStart();
    }
    if (!_engineReady) return;
    try {
      await gopeed.applyMaxRunning(
        settings?.maxConcurrentDownloads ??
            AppSettings.defaultMaxConcurrentDownloads,
      );
    } catch (_) {
      // 设置已持久化；引擎下次启动时会再次下发。
    }
    // 并发数调大后立即补位，不用等当前任务结束。
    unawaited(_pump());
  }

  Future<void> _reloadTasks() async {
    if (_disposed) return;
    final rows = await repository.all();
    if (_disposed) return;
    _tasks
      ..clear()
      ..addAll(rows);
    _notify();
  }

  Future<DownloadTaskRow?> enqueue(
    DownloadRequest request, {
    bool refresh = true,
  }) async {
    try {
      await _ensureEngine();
    } catch (error) {
      throw DownloadException('Gopeed 内核启动失败：$error');
    }
    final root = await _downloadRoot();
    final workDir = p.join(
      root.path,
      'task_${DateTime.now().microsecondsSinceEpoch}',
    );
    // 文件夹下载用相对路径（相册/子目录/文件），统一在这个入口清洗，
    // 避免把 `..`、绝对路径或带斜杠的目录名原样落库。
    final path = DownloadPathPolicy.splitRelative(request.fileName);
    final normalized = DownloadRequest(
      url: request.url,
      fileName: path.relativePath,
      headers: request.headers,
      platform: request.platform,
      accountId: request.accountId,
      cleanupDirFid: request.cleanupDirFid,
      isHls: request.isHls,
      totalSize: request.totalSize,
    );
    final id = await repository.insert(normalized, workDir: workDir);
    if (refresh) await _reloadTasks();
    final row = await repository.byId(id);
    if (row != null && !_disposed) {
      _schedule(id);
    }
    return row;
  }

  /// 把任务放进待运行队列并尽量启动，最多同时运行 [_maxActive] 个。
  ///
  /// 注意：`_active` 表示「真正在轮询内核」的任务，不是数据库里的任务总数。
  /// 大量任务时其余任务保持「等待中」，避免成百上千条状态轮询把主 isolate
  /// 和本机 Gopeed HTTP 接口压垮。
  void _schedule(int id) {
    if (!_active.containsKey(id) && !_pending.contains(id)) {
      _pending.add(id);
    }
    unawaited(_pump());
  }

  Future<void> _pump() async {
    if (_pumping || _disposed) return;
    _pumping = true;
    try {
      while (!_disposed && _pending.isNotEmpty && _active.length < _maxActive) {
        final id = _pending.removeAt(0);
        if (_active.containsKey(id)) continue;
        final row = await repository.byId(id);
        if (row == null ||
            row.status == DownloadStatus.completed ||
            row.status == DownloadStatus.paused) {
          continue;
        }
        final active = _GopeedActive();
        _active[id] = active;
        unawaited(_run(id, active));
      }
    } finally {
      _pumping = false;
      // 任务可能在 pump 等待数据库时极快结束：它的 finally 里调用的 _pump
      // 会被上面的标志挡掉，这里再补一次，避免队列停住。
      if (!_disposed && _pending.isNotEmpty && _active.length < _maxActive) {
        unawaited(_pump());
      }
    }
  }

  Future<void> pause(int id) async {
    final active = _active[id];
    if (active != null) {
      active.paused = true;
      if (active.taskId.isNotEmpty) {
        try {
          await gopeed.pause(active.taskId);
        } catch (_) {}
      }
      await repository.updateStatus(id, DownloadStatus.paused);
      await _reloadTasks();
      _stopTickerIfIdle();
      _notify();
      await _safeStopForeground();
      return;
    }
    final row = await repository.byId(id);
    if (row == null || row.status == DownloadStatus.completed) return;
    _pending.remove(id);
    if (row.engineTaskId.isNotEmpty) {
      try {
        await gopeed.pause(row.engineTaskId);
      } catch (_) {}
    }
    await repository.updateStatus(id, DownloadStatus.paused);
    await _reloadTasks();
  }

  Future<void> resume(int id) async {
    final row = await repository.byId(id);
    if (row == null || row.status == DownloadStatus.completed) return;
    if (_active.containsKey(id) || _pending.contains(id)) return;
    await repository.updateStatus(id, DownloadStatus.queued);
    await _reloadTasks();
    _schedule(id);
  }

  Future<void> retry(int id) async {
    final row = await repository.byId(id);
    if (row == null) return;
    if (row.engineTaskId.isNotEmpty) {
      try {
        await gopeed.remove(row.engineTaskId);
      } catch (_) {}
      await repository.updateEngineTask(id, '');
    }
    await resume(id);
  }

  Future<void> remove(int id, {bool deleteLocal = false}) async {
    _pending.remove(id);
    final active = _active.remove(id);
    active?.cancelled = true;
    final row = await repository.byId(id);
    if (row == null) return;
    if (row.engineTaskId.isNotEmpty) {
      try {
        await gopeed.remove(row.engineTaskId);
      } catch (_) {}
    }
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
    await _safeStopForeground();
  }

  Future<void> pauseAll() async {
    _pending.clear();
    for (final id in List<int>.from(_active.keys)) {
      await pause(id);
    }
    for (final row in List<DownloadTaskRow>.from(_tasks)) {
      if (row.status == DownloadStatus.downloading ||
          row.status == DownloadStatus.queued) {
        await pause(row.id);
      }
    }
  }

  Future<void> resumeAll() async {
    final ids = [
      for (final row in List<DownloadTaskRow>.from(_tasks))
        if (row.status == DownloadStatus.paused ||
            row.status == DownloadStatus.failed)
          row.id,
    ];
    if (ids.isEmpty) return;
    for (final id in ids) {
      await repository.updateStatus(id, DownloadStatus.queued);
    }
    await _reloadTasks();
    for (final id in ids) {
      _schedule(id);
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

  Future<ApkInstallResult> installApk(int id) async {
    final row = await repository.byId(id);
    if (row == null) return ApkInstallResult.failed;
    AppLog.instance.info(
      '安装 APK：任务 $id, saveUri="${row.saveUri}", '
      'path="${p.join(row.workDir, row.fileName)}", fileName="${row.fileName}"',
    );
    final result = await storage.installApk(
      uri: row.saveUri,
      path: p.join(row.workDir, row.fileName),
      fileName: row.fileName,
      taskId: id,
    );
    AppLog.instance.info('安装 APK：任务 $id 结果 ${result.name}');
    return result;
  }

  Future<GopeedRuntimeStatus> engineStatus() async {
    if (!_engineReady) {
      return _engineError == null
          ? const GopeedRuntimeStatus.stopped()
          : GopeedRuntimeStatus.stopped(error: _engineError);
    }
    try {
      return await gopeed.runtimeStatus();
    } catch (error) {
      return GopeedRuntimeStatus.stopped(error: '$error');
    }
  }

  Future<void> _run(int id, _GopeedActive active) async {
    final task = await repository.byId(id);
    try {
      if (task == null ||
          _disposed ||
          active.cancelled ||
          task.status == DownloadStatus.paused) {
        return;
      }
      final chunks = _chunksFor(task.platform);
      _stats[task.id] = DownloadStats(
        phase: DownloadPhase.probing,
        downloadedBytes: task.downloadedSize,
        totalBytes: task.totalSize,
        connections: chunks,
      );
      await repository.updateStatus(task.id, DownloadStatus.queued);
      await _reloadTasks();
      await _safeForegroundStart();
      _ensureTicker();
      _notify();
      final startedAt = DateTime.now();

      await _ensureEngine();
      // 相对路径拆成「子目录 + 纯文件名」交给引擎：opts.name 里带斜杠会被
      // 引擎当纯文件名净化，整批文件会平铺到下载目录根，目录结构丢失。
      final parts = DownloadPathPolicy.splitRelative(task.fileName);
      final downloadDir = Directory(p.join(task.workDir, parts.directory));
      await downloadDir.create(recursive: true);

      Future<String> createTask() {
        return gopeed.createTask(
          url: task.finalUrl.isEmpty ? task.url : task.finalUrl,
          fileName: parts.fileName,
          downloadDir: downloadDir.path,
          headers: _headers(task.headersJson),
          chunks: chunks,
          // 隐藏调试开启后，Gopeed 下载也跳过证书校验，方便抓包。
          skipVerifyCert: NetworkTls.allowBadCertificates,
        );
      }

      var taskId = task.engineTaskId;
      if (taskId.isEmpty) {
        taskId = await createTask();
        await repository.updateEngineTask(task.id, taskId);
      } else {
        try {
          await gopeed.resume(taskId);
        } catch (_) {
          // 旧的任务可能已经被 Gopeed 清理，重新建一个。
          try {
            await gopeed.remove(taskId);
          } catch (_) {}
          taskId = await createTask();
          await repository.updateEngineTask(task.id, taskId);
        }
      }
      active.taskId = taskId;
      // 建任务期间用户可能已经暂停/删除：补一次引擎操作，避免任务在后台偷偷跑。
      if (active.cancelled) {
        try {
          await gopeed.remove(taskId);
        } catch (_) {}
        return;
      }
      if (active.paused) {
        try {
          await gopeed.pause(taskId);
        } catch (_) {}
      }
      var lastPersist = DateTime.now();
      var lastDbStatus = DownloadStatus.queued;
      while (!_disposed && !active.cancelled && !active.paused) {
        final status = await gopeed.taskStatus(taskId);
        final total = status.total > 0 ? status.total : task.totalSize;
        final downloaded = status.downloaded;
        final now = DateTime.now();
        final speed = status.speed.toDouble();
        final remaining = total > downloaded ? total - downloaded : 0;
        final waiting = status.isWaiting;
        final nextDbStatus = waiting
            ? DownloadStatus.queued
            : DownloadStatus.downloading;
        _stats[task.id] = DownloadStats(
          bytesPerSecond: waiting || speed <= 0 ? 0 : speed,
          eta: !waiting && speed > 1
              ? Duration(seconds: (remaining / speed).round())
              : null,
          connections: chunks,
          phase: waiting ? DownloadPhase.probing : DownloadPhase.downloading,
          downloadedBytes: downloaded,
          totalBytes: total,
        );
        if (nextDbStatus != lastDbStatus) {
          lastDbStatus = nextDbStatus;
          await repository.updateStatus(task.id, nextDbStatus);
          await _reloadTasks();
        }
        _notify();
        if (now.difference(lastPersist) >= const Duration(seconds: 1)) {
          lastPersist = now;
          await repository.updateProgress(task.id, downloaded, total);
          await _foregroundUpdate(task, downloaded, total, speed);
        }
        if (status.isDone) {
          await _finish(task, taskId, total, startedAt);
          return;
        }
        if (status.isError) {
          await repository.updateStatus(
            task.id,
            DownloadStatus.failed,
            error: 'Gopeed 下载失败',
          );
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      if (active.paused) {
        await repository.updateStatus(task.id, DownloadStatus.paused);
        await repository.updateProgress(
          task.id,
          _stats[task.id]?.downloadedBytes ?? 0,
          _stats[task.id]?.totalBytes ?? task.totalSize,
        );
      }
    } on GopeedException catch (error) {
      if (task != null) {
        await repository.updateStatus(
          task.id,
          DownloadStatus.failed,
          error: error.message,
        );
      }
    } catch (error) {
      if (!active.cancelled && task != null) {
        await repository.updateStatus(
          task.id,
          DownloadStatus.failed,
          error: '$error',
        );
      }
    } finally {
      if (identical(_active[id], active)) {
        _active.remove(id);
      }
      if (!active.paused && !active.cancelled) {
        _stats.remove(id);
      }
      await _reloadTasks();
      _stopTickerIfIdle();
      _notify();
      await _safeStopForeground();
      unawaited(_pump());
    }
  }

  Future<void> _finish(
    DownloadTaskRow row,
    String taskId,
    int total,
    DateTime startedAt,
  ) async {
    final file = await _findOutputFile(
      Directory(row.workDir),
      preferredName: row.fileName,
    );
    if (file == null) {
      throw const DownloadException('Gopeed 下载完成但未找到文件');
    }
    final downloaded = await file.length();
    final saved = await storage.save(
      path: file.path,
      fileName: row.fileName,
      mimeType: row.mimeType,
      treeUri: settings?.downloadDirectoryUri ?? '',
    );
    _scheduleReveal(saved.uri);
    final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
    await repository.complete(
      row.id,
      saveUri: saved.uri,
      downloaded: downloaded,
      total: total > 0 ? total : downloaded,
      avgSpeed: elapsed <= 0 ? 0 : (downloaded * 1000 / elapsed).round(),
    );
    _stats[row.id] = DownloadStats(
      phase: DownloadPhase.saving,
      downloadedBytes: downloaded,
      totalBytes: total > 0 ? total : downloaded,
      connections: _chunksFor(row.platform),
    );
    _notify();
    try {
      await gopeed.remove(taskId);
    } catch (_) {}
    try {
      await Directory(row.workDir).delete(recursive: true);
    } catch (_) {}
  }

  static Future<File?> _findOutputFile(
    Directory dir, {
    String? preferredName,
  }) async {
    for (var attempt = 0; attempt < 15; attempt++) {
      if (!await dir.exists()) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        continue;
      }
      if (preferredName != null && preferredName.isNotEmpty) {
        final preferred = File(p.join(dir.path, preferredName));
        try {
          if (await preferred.exists() && await preferred.length() > 0) {
            return preferred;
          }
        } catch (_) {}
      }
      File? fallback;
      try {
        await for (final entity in dir.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is! File) continue;
          final name = p.basename(entity.path);
          if (name.startsWith('.')) continue;
          int length;
          try {
            length = await entity.length();
          } catch (_) {
            continue;
          }
          if (length <= 0) continue;
          if (fallback == null) {
            fallback = entity;
          } else {
            try {
              if (length > await fallback.length()) fallback = entity;
            } catch (_) {}
          }
        }
      } catch (_) {}
      if (fallback != null) return fallback;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return null;
  }

  int _chunksFor(String platform) =>
      settings?.downloadThreadsFor(platform) ?? 8;

  void _ensureTicker() {
    if (_ticker != null || _disposed) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_active.isEmpty) return;
      _foregroundTick();
    });
  }

  void _stopTickerIfIdle() {
    if (_active.isNotEmpty) return;
    _ticker?.cancel();
    _ticker = null;
  }

  Future<void> _foregroundTick() async {
    final id = _active.keys.firstOrNull;
    if (id == null) return;
    final row = _tasks.where((e) => e.id == id).firstOrNull;
    final stat = _stats[id];
    if (row == null || stat == null) return;
    await _foregroundUpdate(
      row,
      stat.downloadedBytes,
      stat.totalBytes,
      stat.bytesPerSecond,
    );
  }

  Future<void> _foregroundUpdate(
    DownloadTaskRow row,
    int downloaded,
    int total,
    double speed,
  ) async {
    final progress = total > 0 ? (downloaded * 100 / total).round() : 0;
    try {
      await foreground.update(
        title: row.fileName,
        progress: progress.clamp(0, 100),
        text: total > 0
            ? (settings?.notificationShowSpeed == false
                  ? '$progress%'
                  : '${_formatSpeed(speed)} · $progress%')
            : (settings?.notificationShowSpeed == false
                  ? ''
                  : _formatSpeed(speed)),
      );
    } catch (_) {}
  }

  Future<void> _safeForegroundStart() async {
    if (settings?.keepDownloadWhenLocked == false) return;
    try {
      await foreground.start();
    } catch (_) {}
  }

  Future<void> _safeStopForeground() async {
    if (_active.isNotEmpty) return;
    try {
      await foreground.stop();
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

  /// Windows：下载完成后在资源管理器里定位文件。
  ///
  /// 文件夹 / 批量下载会连续完成多个任务，这里用 1.2s 的防抖等待整批收尾，
  /// 避免一次任务弹出十几个资源管理器窗口。
  void _scheduleReveal(String path) {
    if (!storage.usesLocalFiles ||
        settings?.openFolderAfterDownload != true ||
        _disposed) {
      return;
    }
    _revealPath = path;
    _revealTimer?.cancel();
    _revealTimer = Timer(const Duration(milliseconds: 1200), () {
      if (_disposed ||
          !storage.usesLocalFiles ||
          settings?.openFolderAfterDownload != true) {
        return;
      }
      if (_active.isNotEmpty) {
        final pending = _revealPath;
        if (pending != null) _scheduleReveal(pending);
        return;
      }
      final target = _revealPath;
      _revealPath = null;
      if (target != null) unawaited(storage.reveal(target));
    });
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

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _revealTimer?.cancel();
    _pending.clear();
    for (final active in _active.values) {
      active.cancelled = true;
    }
    _active.clear();
    unawaited(_safeStopForeground());
    unawaited(gopeed.stop());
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

class _GopeedActive {
  String taskId = '';
  bool paused = false;
  bool cancelled = false;
}
