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
import 'dart:typed_data';

import 'upload_io.dart';
import 'upload_models.dart';

class UploadHttpResponse {
  const UploadHttpResponse({
    required this.statusCode,
    required this.body,
    required this.headers,
  });

  final int statusCode;
  final Uint8List body;
  final Map<String, String> headers;

  String get text => utf8.decode(body, allowMalformed: true);
}

/// 上传专用流式 HTTP 客户端。JSON 预请求可以继续用各平台 Dio；
/// 大文件 body 必须走这里，保证不整文件载入内存。
class UploadHttp {
  const UploadHttp();

  Future<UploadHttpResponse> send({
    required String method,
    required String url,
    Map<String, String> headers = const {},
    Stream<List<int>>? body,
    int? contentLength,
    required UploadCancelToken cancelToken,
    void Function(int sent)? onSent,
  }) async {
    cancelToken.throwIfCancelled();
    final client = HttpClient()
      ..autoUncompress = false
      ..connectionTimeout = const Duration(seconds: 20);
    HttpClientRequest? request;
    var sent = 0;
    void abort() {
      try {
        request?.abort();
      } catch (_) {}
    }

    cancelToken.addListener(abort);
    try {
      request = await client.openUrl(method, Uri.parse(url));
      headers.forEach(request.headers.set);
      if (contentLength != null) request.contentLength = contentLength;
      if (body != null) {
        // 不能自己 for 循环 + sink.add：add 只把数据塞进缓冲区，不会等网络，
        // 大文件会在几百毫秒内「跑」到 100%，界面看起来就是停在 0 然后成功。
        // addStream 内部通过 socket.addStream 的 pause/resume 施加背压，
        // 文件流不会被无限读进内存，onSent 也会跟着真实发送节奏前进。
        await request.addStream(
          body.map((chunk) {
            cancelToken.throwIfCancelled();
            sent += chunk.length;
            onSent?.call(sent);
            return chunk;
          }),
        );
      }
      final response = await request.close().timeout(
        const Duration(minutes: 30),
        onTimeout: () => throw const UploadException('上传响应超时'),
      );
      final builder = BytesBuilder(copy: false);
      var total = 0;
      await for (final chunk in response) {
        cancelToken.throwIfCancelled();
        total += chunk.length;
        if (total > 8 * 1024 * 1024) {
          throw const UploadException('上传响应过大');
        }
        builder.add(chunk);
      }
      final responseHeaders = <String, String>{};
      response.headers.forEach((name, values) {
        responseHeaders[name.toLowerCase()] = values.join(',');
      });
      return UploadHttpResponse(
        statusCode: response.statusCode,
        body: builder.takeBytes(),
        headers: responseHeaders,
      );
    } on UploadException {
      rethrow;
    } on SocketException catch (e) {
      if (cancelToken.isCancelled) {
        throw const UploadException('已取消上传', cancelled: true);
      }
      throw UploadException('网络错误：${e.message}');
    } on HttpException catch (e) {
      if (cancelToken.isCancelled) {
        throw const UploadException('已取消上传', cancelled: true);
      }
      throw UploadException('上传请求失败：${e.message}');
    } finally {
      cancelToken.removeListener(abort);
      client.close(force: true);
    }
  }
}

/// 构造 multipart body（用于蓝奏 HTML5UP 这类接口）。
class UploadMultipart {
  UploadMultipart._();

  static String boundary() =>
      '----YunX${DateTime.now().microsecondsSinceEpoch}${DateTime.now().hashCode}';

  static List<int> _field(String boundary, String name, String value) {
    return utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="$name"\r\n\r\n'
      '$value\r\n',
    );
  }

  static List<int> _fileHeader(
    String boundary,
    String field,
    String fileName,
    String mimeType,
  ) {
    return utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="$field"; filename="$fileName"\r\n'
      'Content-Type: $mimeType\r\n\r\n',
    );
  }

  static int length({
    required String boundary,
    required Map<String, String> fields,
    required UploadSource file,
    required String fileField,
  }) {
    var total = 0;
    for (final entry in fields.entries) {
      total += _field(boundary, entry.key, entry.value).length;
    }
    total += _fileHeader(boundary, fileField, file.name, file.mimeType).length;
    total += file.size;
    total += utf8.encode('\r\n--$boundary--\r\n').length;
    return total;
  }

  static Stream<List<int>> stream({
    required String boundary,
    required Map<String, String> fields,
    required UploadIo io,
    required String fileField,
    int start = 0,
    int? end,
  }) async* {
    for (final entry in fields.entries) {
      yield _field(boundary, entry.key, entry.value);
    }
    yield _fileHeader(boundary, fileField, io.source.name, io.source.mimeType);
    yield* io.open(start: start, end: end);
    yield utf8.encode('\r\n--$boundary--\r\n');
  }
}
