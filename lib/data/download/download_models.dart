/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 下载任务状态，数值与 Kotlin 版 `download_task.status` 一致。
abstract final class DownloadStatus {
  static const queued = 0;
  static const downloading = 1;
  static const paused = 2;
  static const completed = 3;
  static const failed = 4;
}

enum DownloadPhase { probing, downloading, saving }

class DownloadRequest {
  const DownloadRequest({
    required this.url,
    required this.fileName,
    this.headers = const {},
    this.platform = '',
    this.accountId,
    this.cleanupDirFid,
    this.isHls = false,
    this.totalSize = 0,
  });

  final String url;
  final String fileName;
  final Map<String, String> headers;
  final String platform;
  final String? accountId;
  final String? cleanupDirFid;
  final bool isHls;

  /// 入队时已知的文件大小（取自网盘直链/文件列表）。
  ///
  /// 排队中的任务还没有任何下载统计，文件夹总进度靠它把「等待中」的字节
  /// 计入分母；否则进度只按正在下载的任务算，会虚高到接近 100%。
  final int totalSize;
}

class DownloadProbe {
  const DownloadProbe({
    required this.finalUrl,
    required this.totalSize,
    required this.supportsRange,
    required this.mimeType,
    required this.etag,
    required this.lastModified,
    required this.suggestedFileName,
  });

  final String finalUrl;
  final int totalSize;
  final bool supportsRange;
  final String mimeType;
  final String etag;
  final String lastModified;
  final String suggestedFileName;
}

class DownloadStats {
  const DownloadStats({
    this.bytesPerSecond = 0,
    this.eta,
    this.connections = 0,
    this.phase = DownloadPhase.probing,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
  });

  final double bytesPerSecond;
  final Duration? eta;
  final int connections;
  final DownloadPhase phase;
  final int downloadedBytes;
  final int totalBytes;

  DownloadStats copyWith({
    double? bytesPerSecond,
    Duration? eta,
    int? connections,
    DownloadPhase? phase,
    int? downloadedBytes,
    int? totalBytes,
  }) {
    return DownloadStats(
      bytesPerSecond: bytesPerSecond ?? this.bytesPerSecond,
      eta: eta ?? this.eta,
      connections: connections ?? this.connections,
      phase: phase ?? this.phase,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
    );
  }
}

class SavedDirectory {
  const SavedDirectory({required this.uri, required this.name});

  final String uri;
  final String name;
}

class SavedDownload {
  const SavedDownload({required this.uri, required this.fileName});

  final String uri;
  final String fileName;
}

class DownloadException implements Exception {
  const DownloadException(this.message, {this.cancelled = false});

  final String message;
  final bool cancelled;

  @override
  String toString() => message;
}

class DownloadCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void throwIfCancelled() {
    if (_cancelled) {
      throw const DownloadException('已取消', cancelled: true);
    }
  }
}
