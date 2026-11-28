/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 上传阶段。与 Kotlin `UploadPhase` 对齐。
enum UploadPhase { preparing, uploading, finishing }

/// 用户选中的本地文件。只保存路径与元数据，上传时按需打开，不整文件载入内存。
class UploadSource {
  const UploadSource({
    required this.path,
    required this.name,
    required this.size,
    required this.mimeType,
  });

  final String path;
  final String name;
  final int size;
  final String mimeType;
}

/// 当前上传文件的展示状态。
class UploadProgress {
  const UploadProgress({
    required this.index,
    required this.count,
    required this.name,
    required this.sent,
    required this.size,
    required this.phase,
    this.cancelling = false,
  });

  final int index;
  final int count;
  final String name;
  final int sent;
  final int size;
  final UploadPhase phase;
  final bool cancelling;

  double get fraction => size <= 0 ? 0 : (sent / size).clamp(0, 1).toDouble();
}

/// 一批上传的最终结果。
class UploadOutcome {
  const UploadOutcome({
    required this.uploaded,
    required this.failed,
    required this.cancelled,
    this.error,
  });

  final int uploaded;
  final int failed;
  final bool cancelled;
  final String? error;
}

class UploadException implements Exception {
  const UploadException(this.message, {this.cancelled = false});

  final String message;
  final bool cancelled;

  @override
  String toString() => message;
}

/// 取消令牌：上传读循环与 HTTP 流都检查它。
class UploadCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List<void Function()>.from(_listeners)) {
      try {
        listener();
      } catch (_) {
        // 取消监听失败不能阻断取消。
      }
    }
    _listeners.clear();
  }

  void throwIfCancelled() {
    if (_cancelled) {
      throw const UploadException('已取消上传', cancelled: true);
    }
  }
}

typedef UploadProgressCallback = void Function(UploadPhase phase, int sent);
