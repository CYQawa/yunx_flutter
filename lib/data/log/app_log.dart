/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/constants.dart';

/// 应用日志与崩溃记录。日志目录在 Android 上就是 files/logs，
/// 原生未捕获异常也会写入同一目录，日志页可以一起读取。
class AppLog {
  AppLog._();

  static final AppLog instance = AppLog._();

  static const int _maxBytes = 1024 * 1024;
  static const String _fileName = 'yunx.log';

  Directory? _directory;
  Future<void> _writeQueue = Future<void>.value();
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  Directory? get directory => _directory;

  /// 等待当前异步日志队列落盘。
  Future<void> flush() => _writeQueue;

  Future<void> init({Directory? directory}) async {
    if (_directory != null) return;
    try {
      _directory =
          directory ??
          Directory(
            p.join((await getApplicationSupportDirectory()).path, 'logs'),
          );
      await _directory!.create(recursive: true);
      await _trimIfNeeded();
      await _write('INFO', '应用启动 v${AppInfo.version}');
    } catch (_) {
      _directory = null;
    }
  }

  /// 一般日志。写入失败不影响业务。
  void info(String message) {
    unawaited(_write('INFO', message));
  }

  void warning(String message) {
    unawaited(_write('WARN', message));
  }

  /// 崩溃日志使用同步写入，尽量保证进程退出前落盘。
  void error(String message, {Object? error, StackTrace? stack}) {
    final text = _format('ERROR', message, error: error, stack: stack);
    final dir = _directory;
    if (dir == null) {
      debugPrint(text);
      return;
    }
    try {
      final file = File(p.join(dir.path, _fileName));
      file.writeAsStringSync(text, mode: FileMode.append, flush: true);
      revision.value++;
    } catch (_) {
      debugPrint(text);
    }
  }

  Future<void> _write(String level, String message) {
    final dir = _directory;
    if (dir == null) return Future<void>.value();
    _writeQueue = _writeQueue.then((_) async {
      try {
        final file = File(p.join(dir.path, _fileName));
        await file.writeAsString(
          _format(level, message),
          mode: FileMode.append,
          flush: true,
        );
        await _trimIfNeeded();
        revision.value++;
      } catch (_) {
        // 日志失败不能影响业务
      }
    });
    return _writeQueue;
  }

  String _format(
    String level,
    String message, {
    Object? error,
    StackTrace? stack,
  }) {
    final now = DateTime.now().toIso8601String();
    final buffer = StringBuffer('[$now] [$level] $message\n');
    if (error != null) buffer.writeln(error);
    if (stack != null) buffer.writeln(stack);
    return buffer.toString();
  }

  Future<void> _trimIfNeeded() async {
    final dir = _directory;
    if (dir == null) return;
    final file = File(p.join(dir.path, _fileName));
    if (!await file.exists()) return;
    final length = await file.length();
    if (length <= _maxBytes) return;
    final bytes = await file.readAsBytes();
    final keep = bytes.sublist(bytes.length - _maxBytes ~/ 2);
    await file.writeAsBytes(keep, flush: true);
  }

  /// 读取 Flutter 日志与原生崩溃日志。
  Future<String> readAll() async {
    final dir = _directory;
    if (dir == null) return '日志目录不可用';
    final files = <File>[];
    if (await dir.exists()) {
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.endsWith('.log')) files.add(entity);
      }
    }
    files.sort((a, b) => b.path.compareTo(a.path));
    if (files.isEmpty) return '暂无日志';
    final buffer = StringBuffer();
    for (final file in files) {
      try {
        buffer.writeln('===== ${p.basename(file.path)} =====');
        buffer.writeln(await file.readAsString());
      } catch (_) {
        // 忽略单个文件读取失败
      }
    }
    return buffer.toString();
  }

  Future<void> clear() async {
    final dir = _directory;
    if (dir == null) return;
    try {
      if (await dir.exists()) {
        await for (final entity in dir.list()) {
          if (entity is File && entity.path.endsWith('.log')) {
            await entity.delete();
          }
        }
      }
      await _write('INFO', '日志已清空');
      revision.value++;
    } catch (_) {
      // 清空失败不影响业务
    }
  }
}
