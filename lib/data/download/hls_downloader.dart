/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'download_http.dart';
import 'download_models.dart';

class _HlsVariant {
  const _HlsVariant(this.url, this.bandwidth);

  final Uri url;
  final int bandwidth;
}

/// 未加密 HLS 顺序下载。加密/字节区间播放列表直接拒绝。
class HlsDownloader {
  HlsDownloader({DownloadHttpClient? http})
    : http = http ?? DownloadHttpClient();

  final DownloadHttpClient http;

  static const maxPlaylistBytes = 1024 * 1024;
  static const maxSegments = 20000;

  Future<String> download({
    required Uri url,
    required Map<String, String> headers,
    required String workDir,
    required DownloadCancelToken cancelToken,
    required void Function(int bytes, int segments) onProgress,
  }) async {
    final playlist = await _mediaPlaylist(
      url,
      headers: headers,
      cancelToken: cancelToken,
    );
    final segments = playlist.segments;
    if (segments.length > maxSegments) {
      throw const DownloadException('HLS 分片数量超过限制');
    }
    await Directory(workDir).create(recursive: true);
    final target = File(p.join(workDir, 'data.hls'));
    final raf = await target.open(mode: FileMode.writeOnly);
    var downloaded = 0;
    var done = 0;
    try {
      if (playlist.initUrl != null) {
        final init = await http.openStream(
          playlist.initUrl!,
          headers: _headersFor(url, playlist.initUrl!, headers),
          cancelToken: cancelToken,
        );
        downloaded += await _write(raf, init.stream);
      }
      for (final segmentUrl in segments) {
        cancelToken.throwIfCancelled();
        final response = await http.openStream(
          segmentUrl,
          headers: _headersFor(url, segmentUrl, headers),
          cancelToken: cancelToken,
        );
        try {
          downloaded += await _write(raf, response.stream);
        } finally {
          // response stream 已消费
        }
        done++;
        onProgress(downloaded, done);
      }
      await raf.flush();
    } finally {
      await raf.close();
    }
    return target.path;
  }

  Future<_MediaPlaylist> _mediaPlaylist(
    Uri uri, {
    required Map<String, String> headers,
    required DownloadCancelToken cancelToken,
  }) async {
    var current = uri;
    for (var redirects = 0; redirects < 6; redirects++) {
      final response = await http.openStream(
        current,
        headers: _headersFor(uri, current, headers),
        cancelToken: cancelToken,
      );
      final text = await _readText(response.stream);
      if (!text.trimLeft().startsWith('#EXTM3U')) {
        throw const DownloadException('HLS 播放列表格式不正确');
      }
      if (text.contains('#EXT-X-STREAM-INF')) {
        final variants = _variants(text, current);
        if (variants.isEmpty) {
          throw const DownloadException('HLS master 播放列表没有可用清晰度');
        }
        variants.sort((a, b) => b.bandwidth.compareTo(a.bandwidth));
        current = variants.first.url;
        continue;
      }
      return _media(text, current);
    }
    throw const DownloadException('HLS 播放列表重定向次数过多');
  }

  _MediaPlaylist _media(String text, Uri base) {
    final lines = const LineSplitter().convert(text);
    final segments = <Uri>[];
    Uri? initUrl;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.startsWith('#EXT-X-KEY')) {
        throw const DownloadException('暂不支持加密 HLS');
      }
      if (line.startsWith('#EXT-X-BYTERANGE')) {
        throw const DownloadException('暂不支持 HLS 字节区间');
      }
      if (line.startsWith('#EXT-X-MAP:')) {
        final match = RegExp(r'URI="([^"]+)"').firstMatch(line);
        if (match != null) initUrl = base.resolve(match.group(1)!);
        continue;
      }
      if (line.startsWith('#EXTINF') && i + 1 < lines.length) {
        final next = lines[i + 1].trim();
        if (next.isNotEmpty && !next.startsWith('#')) {
          segments.add(base.resolve(next));
          i++;
        }
      }
    }
    if (segments.isEmpty) throw const DownloadException('HLS 没有可下载分片');
    return _MediaPlaylist(segments, initUrl);
  }

  List<_HlsVariant> _variants(String text, Uri base) {
    final lines = const LineSplitter().convert(text);
    final result = <_HlsVariant>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
      final match = RegExp(r'BANDWIDTH=(\d+)').firstMatch(line);
      final bandwidth = int.tryParse(match?.group(1) ?? '') ?? 0;
      for (var j = i + 1; j < lines.length; j++) {
        final next = lines[j].trim();
        if (next.isEmpty) continue;
        if (!next.startsWith('#')) {
          result.add(_HlsVariant(base.resolve(next), bandwidth));
          break;
        }
      }
    }
    return result;
  }

  Future<String> _readText(Stream<List<int>> stream) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (builder.length + chunk.length > maxPlaylistBytes) {
        throw const DownloadException('HLS 播放列表过大');
      }
      builder.add(chunk);
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  Future<int> _write(RandomAccessFile raf, Stream<List<int>> stream) async {
    var count = 0;
    await for (final chunk in stream) {
      await raf.writeFrom(chunk);
      count += chunk.length;
    }
    return count;
  }

  static Map<String, String> _headersFor(
    Uri origin,
    Uri target,
    Map<String, String> headers,
  ) {
    if (origin.host == target.host) return headers;
    return {
      for (final entry in headers.entries)
        if (![
          'cookie',
          'authorization',
          'origin',
          'referer',
        ].contains(entry.key.toLowerCase()))
          entry.key: entry.value,
    };
  }

  void dispose() => http.close();
}

class _MediaPlaylist {
  const _MediaPlaylist(this.segments, this.initUrl);

  final List<Uri> segments;
  final Uri? initUrl;
}
