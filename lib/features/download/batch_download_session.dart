/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../data/log/app_log.dart';
import '../../data/network/quark_models.dart';
import '../../ui/format.dart';

enum BatchDownloadPhase { running, completed, interrupted }

enum BatchDownloadEntryKind { added, failed }

/// 批量下载弹窗里的一条实时记录。
class BatchDownloadEntry {
  const BatchDownloadEntry({
    required this.kind,
    required this.name,
    this.detail = '',
  });

  final BatchDownloadEntryKind kind;
  final String name;
  final String detail;
}

/// 批量下载 / 文件夹递归下载的扫描与入队会话。
///
/// 边扫描边取直链、边入队，不做「先收集全部再处理」：
/// - 采用迭代队列而不是递归，避免深目录爆栈；
/// - 一次只处理一个文件，避免同时打爆网盘接口；
/// - 界面只保留最近 [maxVisibleEntries] 条记录，计数不受影响；
/// - 任务交给 [DownloadController] 排队，不会为每个文件各起一条轮询。
class BatchDownloadSession extends ChangeNotifier {
  BatchDownloadSession({
    required this.roots,
    required this.listChildren,
    required this.resolveLink,
    required this.enqueue,
    this.maxFiles = 5000,
    this.maxDepth = 32,
  });

  final List<ShareFile> roots;
  final Future<List<ShareFile>> Function(ShareFile folder) listChildren;
  final Future<DownloadLink> Function(ShareFile file) resolveLink;
  final Future<void> Function(
    DownloadLink link,
    String relativePath,
    int totalSize,
  )
  enqueue;

  /// 单次批量下载最多展开的文件数，防止超大目录把任务表和界面撑爆。
  final int maxFiles;
  final int maxDepth;

  static const int maxVisibleEntries = 200;
  static const Duration _notifyInterval = Duration(milliseconds: 100);

  final Queue<_QueuedItem> _queue = Queue<_QueuedItem>();
  final List<BatchDownloadEntry> _entries = [];

  bool _started = false;
  bool _disposed = false;
  bool _cancelRequested = false;
  bool _limitReached = false;
  BatchDownloadPhase _phase = BatchDownloadPhase.running;

  int _discovered = 0;
  int _added = 0;
  int _failed = 0;
  int _folders = 0;
  int _addedBytes = 0;
  String _current = '正在准备…';
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  List<BatchDownloadEntry> get entries => List.unmodifiable(_entries);
  BatchDownloadPhase get phase => _phase;
  bool get isRunning => _phase == BatchDownloadPhase.running;
  int get discovered => _discovered;
  int get added => _added;
  int get failed => _failed;
  int get folders => _folders;
  int get addedBytes => _addedBytes;
  String get current => _current;

  String get summary {
    if (_phase == BatchDownloadPhase.running) {
      return '已发现 $_discovered 个文件，正在加入下载队列';
    }
    final head = _phase == BatchDownloadPhase.interrupted
        ? (_limitReached ? '已达到文件上限' : '已中断')
        : (_added == 0 ? '没有找到可下载的文件' : '已完成');
    final parts = [
      if (_added > 0) '已加入 $_added 个文件',
      if (_failed > 0) '$_failed 个失败',
    ];
    if (parts.isEmpty) return head;
    return '$head，${parts.join('，')}';
  }

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    for (final root in roots) {
      if (root.isDir) {
        _queue.add(_QueuedItem(root, root.name, 0));
      } else {
        _discovered++;
        _queue.add(_QueuedItem(root, '', 0));
      }
    }
    try {
      while (_queue.isNotEmpty) {
        if (_cancelRequested || _disposed) break;
        final item = _queue.removeFirst();
        _current = item.path.isEmpty ? item.file.name : item.path;
        if (item.file.isDir) {
          await _collectFolder(item);
        } else {
          await _addFile(item);
        }
        _notify();
      }
    } catch (error, stack) {
      _failed++;
      _addEntry(
        BatchDownloadEntry(
          kind: BatchDownloadEntryKind.failed,
          name: roots.isEmpty ? '批量下载' : roots.first.name,
          detail: _message(error),
        ),
      );
      AppLog.instance.error('批量下载异常', error: error, stack: stack);
    } finally {
      if (!_disposed) {
        if (_limitReached) {
          _phase = BatchDownloadPhase.interrupted;
          _current = '已达到 $maxFiles 个文件上限';
        } else if (_cancelRequested) {
          _phase = BatchDownloadPhase.interrupted;
          _current = '已中断';
        } else {
          _phase = BatchDownloadPhase.completed;
          _current = '';
        }
        _notify(force: true);
      }
    }
  }

  /// 中断扫描：停止后续文件，已经加入下载队列的任务保留。
  void cancel() {
    if (!isRunning || _cancelRequested) return;
    _cancelRequested = true;
    _current = '正在中断…';
    _notify(force: true);
  }

  Future<void> _collectFolder(_QueuedItem item) async {
    if (_limitReached) return;
    if (item.depth >= maxDepth) {
      _failed++;
      _addEntry(
        BatchDownloadEntry(
          kind: BatchDownloadEntryKind.failed,
          name: item.path,
          detail: '目录层级过深，已跳过',
        ),
      );
      return;
    }
    _folders++;
    try {
      final children = await listChildren(item.file);
      for (final child in children) {
        if (_cancelRequested || _disposed) return;
        final path = _join(item.path, child.name);
        if (child.isDir) {
          _queue.add(_QueuedItem(child, path, item.depth + 1));
          continue;
        }
        if (_discovered >= maxFiles) {
          _limitReached = true;
          _addEntry(
            BatchDownloadEntry(
              kind: BatchDownloadEntryKind.failed,
              name: item.path.isEmpty ? item.file.name : item.path,
              detail: '文件数已达到 $maxFiles 个上限，剩余文件未加入',
            ),
          );
          return;
        }
        _discovered++;
        _queue.add(_QueuedItem(child, path, item.depth + 1));
      }
    } catch (error, stack) {
      _failed++;
      AppLog.instance.error(
        '批量下载：读取文件夹失败 ${item.path.isEmpty ? item.file.name : item.path}',
        error: error,
        stack: stack,
      );
      _addEntry(
        BatchDownloadEntry(
          kind: BatchDownloadEntryKind.failed,
          name: item.path.isEmpty ? item.file.name : item.path,
          detail: '无法读取文件夹：${_message(error)}',
        ),
      );
    }
  }

  Future<void> _addFile(_QueuedItem item) async {
    try {
      final link = await resolveLink(item.file);
      if (_cancelRequested || _disposed) return;
      final path = item.path.isEmpty
          ? (link.fileName.isEmpty ? item.file.name : link.fileName)
          : item.path;
      final size = link.size > 0 ? link.size : item.file.size;
      await enqueue(link, path, size);
      _added++;
      _addedBytes += size;
      _addEntry(
        BatchDownloadEntry(
          kind: BatchDownloadEntryKind.added,
          name: path,
          detail: size > 0 ? formatBytes(size) : '已加入下载队列',
        ),
      );
    } catch (error, stack) {
      _failed++;
      AppLog.instance.error(
        '批量下载：加入任务失败 ${item.path.isEmpty ? item.file.name : item.path}',
        error: error,
        stack: stack,
      );
      _addEntry(
        BatchDownloadEntry(
          kind: BatchDownloadEntryKind.failed,
          name: item.path.isEmpty ? item.file.name : item.path,
          detail: _message(error),
        ),
      );
    }
  }

  String _join(String prefix, String name) =>
      prefix.isEmpty ? name : '$prefix/$name';

  String _message(Object error) {
    final text = '$error';
    return text.startsWith('Exception: ')
        ? text.substring('Exception: '.length)
        : text;
  }

  void _addEntry(BatchDownloadEntry entry) {
    _entries.add(entry);
    if (_entries.length > maxVisibleEntries) {
      _entries.removeAt(0);
    }
    _notify();
  }

  void _notify({bool force = false}) {
    if (_disposed) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastNotify) < _notifyInterval) return;
    _lastNotify = now;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelRequested = true;
    super.dispose();
  }
}

class _QueuedItem {
  const _QueuedItem(this.file, this.path, this.depth);

  final ShareFile file;

  /// 相对路径；根目录文件为空，入队时使用直链返回的文件名。
  final String path;
  final int depth;
}
