/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/foundation.dart';

import '../auth/account_repository.dart';
import '../cloud/drive_provider.dart';
import 'upload_io.dart';
import 'upload_models.dart';

/// 一批上传的执行器：逐个文件串行上传，首个失败即停止（对齐 Kotlin UploadRunner）。
class UploadRunner extends ChangeNotifier {
  UploadProgress? _progress;
  UploadCancelToken? _token;
  bool _running = false;
  bool _disposed = false;

  UploadProgress? get progress => _progress;
  bool get isRunning => _running;
  bool get cancelling => _progress?.cancelling ?? false;

  void cancel() {
    final token = _token;
    if (token == null || _progress == null) return;
    token.cancel();
    _setProgress(_progress!.copyWithCancelling());
  }

  void _setProgress(UploadProgress value) {
    _progress = value;
    if (!_disposed) notifyListeners();
  }

  Future<UploadOutcome> start({
    required DriveProvider provider,
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required List<UploadSource> sources,
  }) async {
    if (_running || sources.isEmpty) {
      return const UploadOutcome(
        uploaded: 0,
        failed: 0,
        cancelled: false,
        error: '没有选择可上传的文件',
      );
    }
    _running = true;
    final token = UploadCancelToken();
    _token = token;
    var uploaded = 0;
    var failed = 0;
    var cancelled = false;
    String? error;
    try {
      for (var i = 0; i < sources.length; i++) {
        token.throwIfCancelled();
        final source = sources[i];
        final io = UploadIo(
          source: source,
          cancelToken: token,
          onProgress: (phase, sent) {
            _setProgress(
              UploadProgress(
                index: i + 1,
                count: sources.length,
                name: source.name,
                sent: sent,
                size: source.size,
                phase: phase,
                cancelling: token.isCancelled,
              ),
            );
          },
        );
        _setProgress(
          UploadProgress(
            index: i + 1,
            count: sources.length,
            name: source.name,
            sent: 0,
            size: source.size,
            phase: UploadPhase.preparing,
          ),
        );
        try {
          await provider.uploadFile(
            account: account,
            parentFid: parentFid,
            parentPath: parentPath,
            source: source,
            io: io,
          );
          uploaded++;
        } on UploadException catch (e) {
          if (e.cancelled || token.isCancelled) {
            cancelled = true;
          } else {
            failed = 1;
            error = '上传失败：${source.name}：${e.message}';
          }
          break;
        } catch (e) {
          if (token.isCancelled) {
            cancelled = true;
          } else {
            failed = 1;
            error = '上传失败：${source.name}：$e';
          }
          break;
        }
      }
    } on UploadException catch (e) {
      cancelled = e.cancelled || token.isCancelled;
      error = cancelled ? null : e.message;
    } finally {
      _running = false;
      _token = null;
      _progress = null;
      if (!_disposed) notifyListeners();
    }
    return UploadOutcome(
      uploaded: uploaded,
      failed: failed,
      cancelled: cancelled,
      error: error,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _token?.cancel();
    super.dispose();
  }
}

extension on UploadProgress {
  UploadProgress copyWithCancelling() => UploadProgress(
    index: index,
    count: count,
    name: name,
    sent: sent,
    size: size,
    phase: phase,
    cancelling: true,
  );
}
