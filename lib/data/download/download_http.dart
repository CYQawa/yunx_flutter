/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:io';

import 'download_models.dart';
import 'http_range_policy.dart';

class DownloadHttpResponse {
  const DownloadHttpResponse({
    required this.statusCode,
    required this.finalUri,
    required this.contentRange,
    required this.contentLength,
    required this.contentType,
    required this.etag,
    required this.lastModified,
    required this.fileName,
    required this.stream,
    this.abort,
    this.detach,
  });

  final int statusCode;
  final Uri finalUri;
  final HttpContentRange? contentRange;
  final int? contentLength;
  final String contentType;
  final String etag;
  final String lastModified;
  final String fileName;
  final Stream<List<int>> stream;

  /// 取消 token 触发时直接 abort 底层请求，让 in-flight Range 立刻停止。
  final void Function()? abort;

  /// 响应流消费完毕后移除 cancelToken 监听，避免长任务累积监听器。
  final void Function()? detach;
}

/// 直链下载的 HTTP 客户端。
///
/// 不使用 Dio 的 JSON/解压转换，保证 Range 响应与原文件字节一一对应。
class DownloadHttpClient {
  DownloadHttpClient({HttpClient? client})
    : _client = client ?? (HttpClient()..autoUncompress = false);

  final HttpClient _client;

  static const _sensitiveHeaders = {
    'cookie',
    'authorization',
    'origin',
    'referer',
  };
  static const _maxRedirects = 5;

  void close() => _client.close(force: true);

  Future<DownloadProbe> probe(
    Uri uri, {
    required Map<String, String> headers,
    required DownloadCancelToken cancelToken,
  }) async {
    cancelToken.throwIfCancelled();
    final range = await _open(
      uri,
      headers: {...headers, 'Range': 'bytes=0-0'},
      cancelToken: cancelToken,
    );
    final contentRange = range.contentRange;
    final contentType = range.contentType;
    if (contentType.toLowerCase().contains('text/html')) {
      _drain(range.stream);
      range.detach?.call();
      throw const DownloadException('下载地址返回了网页而不是文件，链接可能已失效');
    }
    if (range.statusCode == 206 &&
        contentRange != null &&
        contentRange.start == 0 &&
        contentRange.end == 0 &&
        contentRange.total != null) {
      _drain(range.stream);
      range.detach?.call();
      return DownloadProbe(
        finalUrl: range.finalUri.toString(),
        totalSize: contentRange.total!,
        supportsRange: true,
        mimeType: contentType,
        etag: range.etag,
        lastModified: range.lastModified,
        suggestedFileName: range.fileName,
      );
    }
    _drain(range.stream);
    range.detach?.call();

    // 服务器不接受 bytes=0-0：退化为普通 GET 读 Content-Length。
    final fallback = await _open(
      uri,
      headers: headers,
      cancelToken: cancelToken,
    );
    final total = fallback.contentLength ?? 0;
    if (fallback.contentType.toLowerCase().contains('text/html')) {
      _drain(fallback.stream);
      fallback.detach?.call();
      throw const DownloadException('下载地址返回了网页而不是文件，链接可能已失效');
    }
    _drain(fallback.stream);
    fallback.detach?.call();
    return DownloadProbe(
      finalUrl: fallback.finalUri.toString(),
      totalSize: total < 0 ? 0 : total,
      supportsRange: false,
      mimeType: fallback.contentType,
      etag: fallback.etag,
      lastModified: fallback.lastModified,
      suggestedFileName: fallback.fileName,
    );
  }

  Future<DownloadHttpResponse> openRange(
    Uri uri, {
    required Map<String, String> headers,
    required int start,
    required int end,
    required DownloadCancelToken cancelToken,
  }) {
    return _open(
      uri,
      headers: {...headers, 'Range': 'bytes=$start-$end'},
      cancelToken: cancelToken,
    );
  }

  Future<DownloadHttpResponse> openStream(
    Uri uri, {
    required Map<String, String> headers,
    required DownloadCancelToken cancelToken,
  }) {
    return _open(uri, headers: headers, cancelToken: cancelToken);
  }

  Future<DownloadHttpResponse> _open(
    Uri uri, {
    required Map<String, String> headers,
    required DownloadCancelToken cancelToken,
  }) async {
    var current = uri;
    var currentHeaders = Map<String, String>.from(headers);
    for (var redirects = 0; redirects <= _maxRedirects; redirects++) {
      cancelToken.throwIfCancelled();
      final request = await _client
          .getUrl(current)
          .timeout(const Duration(seconds: 15));
      void abortRequest() {
        try {
          request.abort();
        } catch (_) {}
      }

      cancelToken.addListener(abortRequest);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      for (final entry in currentHeaders.entries) {
        request.headers.set(entry.key, entry.value);
      }
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.isRedirect) {
        cancelToken.removeListener(abortRequest);
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || location.isEmpty) {
          throw const DownloadException('下载地址重定向缺少目标地址');
        }
        final next = current.resolve(location);
        if (next.host != current.host) {
          currentHeaders = {
            for (final entry in currentHeaders.entries)
              if (!_sensitiveHeaders.contains(entry.key.toLowerCase()))
                entry.key: entry.value,
          };
        }
        current = next;
        continue;
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        await response.drain<void>();
        throw DownloadException(
          response.statusCode == 401 || response.statusCode == 403
              ? '下载链接已过期或无权访问，请重新解析'
              : '下载请求失败（HTTP ${response.statusCode}）',
        );
      }
      return DownloadHttpResponse(
        statusCode: response.statusCode,
        finalUri: current,
        contentRange: HttpContentRange.parse(
          response.headers.value(HttpHeaders.contentRangeHeader),
        ),
        contentLength: response.contentLength > 0
            ? response.contentLength
            : int.tryParse(
                response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
              ),
        contentType: response.headers.contentType?.mimeType ?? '',
        etag: response.headers.value(HttpHeaders.etagHeader) ?? '',
        lastModified:
            response.headers.value(HttpHeaders.lastModifiedHeader) ?? '',
        fileName: _fileNameFromDisposition(
          response.headers.value('content-disposition'),
        ),
        stream: response,
        abort: abortRequest,
        detach: () => cancelToken.removeListener(abortRequest),
      );
    }
    throw const DownloadException('下载地址重定向次数过多');
  }

  static String _fileNameFromDisposition(String? value) {
    if (value == null || value.isEmpty) return '';
    final star = RegExp(
      r"filename\*=UTF-8''([^;]+)",
      caseSensitive: false,
    ).firstMatch(value);
    if (star != null) {
      try {
        return Uri.decodeComponent(star.group(1)!);
      } catch (_) {}
    }
    final normal = RegExp(
      r'filename="?([^";]+)"?',
      caseSensitive: false,
    ).firstMatch(value);
    return normal?.group(1)?.trim() ?? '';
  }

  static void _drain(Stream<List<int>> stream) {
    final subscription = stream.listen(null, onError: (_) {});
    unawaited(subscription.cancel());
  }
}
