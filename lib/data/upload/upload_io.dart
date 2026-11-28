/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'upload_models.dart';

/// 单个文件的上传 I/O：按区间读流、流式计算摘要、进度节流。
class UploadIo {
  UploadIo({
    required this.source,
    required this.cancelToken,
    required this.onProgress,
  }) : _file = File(source.path);

  final UploadSource source;
  final UploadCancelToken cancelToken;
  final UploadProgressCallback onProgress;
  final File _file;

  static const int _progressIntervalMs = 120;
  int _lastEmit = 0;
  UploadPhase? _lastPhase;

  void progress(UploadPhase phase, int sent) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_lastPhase == phase &&
        now - _lastEmit < _progressIntervalMs &&
        sent < source.size) {
      return;
    }
    _lastPhase = phase;
    _lastEmit = now;
    onProgress(phase, sent.clamp(0, source.size));
  }

  Stream<List<int>> open({int start = 0, int? end}) {
    cancelToken.throwIfCancelled();
    final actualEnd = end ?? source.size;
    if (start < 0 || actualEnd < start || actualEnd > source.size) {
      throw const UploadException('上传文件读取范围无效');
    }
    return _file.openRead(start, actualEnd).map((chunk) {
      cancelToken.throwIfCancelled();
      return chunk;
    });
  }

  Future<Uint8List> read({int start = 0, int? end}) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in open(start: start, end: end)) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Future<String> digest(String algorithm, {int start = 0, int? end}) async {
    final Hash hash = switch (algorithm.toUpperCase()) {
      'MD5' => md5,
      'SHA-1' || 'SHA1' => sha1,
      'SHA-256' || 'SHA256' => sha256,
      _ => throw UploadException('不支持的上传摘要算法：$algorithm'),
    };
    final sink = _DigestSink();
    final conversion = hash.startChunkedConversion(sink);
    await for (final chunk in open(start: start, end: end)) {
      conversion.add(chunk);
    }
    conversion.close();
    final value = sink.value;
    if (value == null) throw const UploadException('上传文件摘要计算失败');
    return value.toString();
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
