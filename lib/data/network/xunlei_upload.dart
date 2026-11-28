/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../upload/upload_http.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';

/// 迅雷上传的纯计算部分（对齐 Android 版 XunleiApi.upload 与 UploadSigning.gcid）。
///
/// 迅雷先按块计算 SHA-1，再把所有二进制摘要拼起来做一次 SHA-1 得到 gcid；
/// 分块大小随文件大小翻倍，但不超过 2 MiB、块数不超过 512。
class XunleiUploadPlan {
  XunleiUploadPlan._();

  static const int initialBlockSize = 0x40000;
  static const int maxBlockSize = 0x200000;
  static const int blockLimit = 0x200;

  /// 与 Kotlin 的 `while (size / blockSize > 0x200 && blockSize < 0x200000)` 一致。
  static int blockSize(int fileSize) {
    var value = initialBlockSize;
    while (fileSize ~/ value > blockLimit && value < maxBlockSize) {
      value *= 2;
    }
    return value;
  }

  static int blockCount(int fileSize) {
    final value = blockSize(fileSize);
    return max(1, (fileSize + value - 1) ~/ value);
  }

  /// 每个块是左闭右开区间 `[start, end)`。
  static List<(int, int)> blockRanges(int fileSize) {
    final value = blockSize(fileSize);
    final count = blockCount(fileSize);
    return [
      for (var i = 0; i < count; i++)
        (i * value, min(fileSize, (i + 1) * value)),
    ];
  }

  /// 把各块的原始 SHA-1 摘要按顺序拼接后再 SHA-1，取大写十六进制。
  static String gcid(Iterable<List<int>> blockDigests) {
    final builder = BytesBuilder(copy: false);
    for (final digest in blockDigests) {
      builder.add(digest);
    }
    return sha1.convert(builder.takeBytes()).toString().toUpperCase();
  }

  /// 便捷入口：`UploadIo.digest` 返回小写十六进制，这里先还原成原始字节。
  static String gcidFromHex(Iterable<String> blockDigests) =>
      gcid([for (final value in blockDigests) _hexBytes(value)]);

  /// 预创建请求体字段。键顺序与 Kotlin JSONObject.put 顺序一致。
  static Map<String, dynamic> precreateFields({
    required String parentId,
    required String name,
    required int size,
    required String gcid,
  }) => {
    'kind': 'drive#file',
    'parent_id': parentId,
    'name': name,
    'size': size,
    'hash': gcid,
    'upload_type': 'UPLOAD_TYPE_RESUMABLE',
    'space': '',
  };

  static String precreateBody({
    required String parentId,
    required String name,
    required int size,
    required String gcid,
  }) => jsonEncode(
    precreateFields(parentId: parentId, name: name, size: size, gcid: gcid),
  );

  static Uint8List _hexBytes(String value) {
    if (value.length.isOdd) {
      throw const UploadException('上传文件摘要计算失败');
    }
    final result = Uint8List(value.length ~/ 2);
    for (var i = 0; i < result.length; i++) {
      final byte = int.tryParse(value.substring(i * 2, i * 2 + 2), radix: 16);
      if (byte == null) {
        throw const UploadException('上传文件摘要计算失败');
      }
      result[i] = byte;
    }
    return result;
  }
}

/// 一次 S3 请求的 URL 与请求头。
class XunleiS3SignedRequest {
  const XunleiS3SignedRequest({required this.url, required this.headers});

  final String url;
  final Map<String, String> headers;
}

/// 迅雷 S3 使用的 AWS Signature V4 签名器（对齐 UploadIo.kt 的 s3Multipart）。
///
/// 只签 Host、x-amz-content-sha256、x-amz-date 与可选的 x-amz-security-token，
/// 与 Kotlin 版本保持一致；Content-Type 会随请求发送但不参与签名。
class XunleiS3Signer {
  const XunleiS3Signer({
    required this.accessKey,
    required this.secretKey,
    this.securityToken = '',
    this.region = 'xunlei',
  });

  final String accessKey;
  final String secretKey;
  final String securityToken;
  final String region;

  XunleiS3SignedRequest sign({
    required String method,
    required String origin,
    required String path,
    required Map<String, String> query,
    required String host,
    required String stamp,
    required String contentHash,
    required String contentType,
  }) {
    final date = stamp.substring(0, 8);
    final signedHeaders = <String, String>{
      'host': host,
      'x-amz-content-sha256': contentHash,
      'x-amz-date': stamp,
      if (securityToken.isNotEmpty) 'x-amz-security-token': securityToken,
    };
    final headerNames = (signedHeaders.keys.toList()..sort()).join(';');
    final canonicalQuery = (query.keys.toList()..sort())
        .map(
          (key) =>
              '${escapeUriComponent(key)}='
              '${escapeUriComponent(query[key]!)}',
        )
        .join('&');
    final canonicalHeaders = (signedHeaders.keys.toList()..sort())
        .map((key) => '$key:${signedHeaders[key]}\n')
        .join();
    final canonical =
        '$method\n$path\n$canonicalQuery\n$canonicalHeaders\n'
        '$headerNames\n$contentHash';
    final scope = '$date/$region/s3/aws4_request';
    final toSign =
        'AWS4-HMAC-SHA256\n$stamp\n$scope\n'
        '${_sha256Hex(canonical)}';
    final signature = _hex(_hmacSha256(_signingKey(date), utf8.encode(toSign)));
    final headers = <String, String>{
      'Host': host,
      'x-amz-content-sha256': contentHash,
      'x-amz-date': stamp,
      'Content-Type': contentType,
      'Authorization':
          'AWS4-HMAC-SHA256 '
          'Credential=$accessKey/$scope, '
          'SignedHeaders=$headerNames, Signature=$signature',
      if (securityToken.isNotEmpty) 'x-amz-security-token': securityToken,
    };
    final queryString = canonicalQuery.isEmpty ? '' : '?$canonicalQuery';
    return XunleiS3SignedRequest(
      url: '$origin$path$queryString',
      headers: headers,
    );
  }

  List<int> _signingKey(String date) {
    var key = _hmacSha256(utf8.encode('AWS4$secretKey'), utf8.encode(date));
    key = _hmacSha256(key, utf8.encode(region));
    key = _hmacSha256(key, utf8.encode('s3'));
    return _hmacSha256(key, utf8.encode('aws4_request'));
  }

  static List<int> _hmacSha256(List<int> key, List<int> data) =>
      Hmac(sha256, key).convert(data).bytes;

  static String _sha256Hex(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  static String _hex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

  /// RFC 3986：只保留 A-Z a-z 0-9 - . _ ~，其余按 UTF-8 百分号编码。
  static String escapeUriComponent(String value) {
    final buffer = StringBuffer();
    for (final byte in utf8.encode(value)) {
      final unreserved =
          (byte >= 0x30 && byte <= 0x39) ||
          (byte >= 0x41 && byte <= 0x5A) ||
          (byte >= 0x61 && byte <= 0x7A) ||
          byte == 0x2D ||
          byte == 0x2E ||
          byte == 0x5F ||
          byte == 0x7E;
      if (unreserved) {
        buffer.writeCharCode(byte);
      } else {
        buffer.write(
          '%${byte.toRadixString(16).padLeft(2, '0').toUpperCase()}',
        );
      }
    }
    return buffer.toString();
  }
}

/// 迅雷云盘 S3 分段上传（对齐 UploadIo.kt 的 `s3Multipart`）。
class XunleiS3Uploader {
  XunleiS3Uploader({
    required this.io,
    required this.source,
    UploadHttp? http,
    DateTime Function()? clock,
  }) : _http = http ?? const UploadHttp(),
       _clock = clock ?? DateTime.now;

  final UploadIo io;
  final UploadSource source;
  final UploadHttp _http;
  final DateTime Function() _clock;

  static const int minPartSize = 8 * 1024 * 1024;

  /// [endpoint]/[bucket]/[objectKey]/[accessKey]/[secretKey] 必须完整，
  /// 否则与 Kotlin 一样报「网盘未返回完整上传凭据」。
  Future<void> upload({
    required String endpoint,
    required String bucket,
    required String objectKey,
    required String accessKey,
    required String secretKey,
    required String securityToken,
  }) async {
    if (endpoint.trim().isEmpty ||
        bucket.trim().isEmpty ||
        objectKey.trim().isEmpty ||
        accessKey.trim().isEmpty ||
        secretKey.trim().isEmpty) {
      throw const UploadException('网盘未返回完整上传凭据');
    }
    var base = endpoint.trim();
    if (!base.startsWith('http://') && !base.startsWith('https://')) {
      base = 'https://$base';
    }
    final schemeEnd = base.indexOf('://') + 3;
    final originRest = base.substring(schemeEnd).replaceAll(RegExp(r'/+$'), '');
    final host = originRest.split('/').first;
    final finalHost = host.startsWith('$bucket.') ? host : '$bucket.$host';
    final origin = base.substring(0, schemeEnd) + finalHost;
    final path =
        '/${objectKey.split('/').map(XunleiS3Signer.escapeUriComponent).join('/')}';
    final signer = XunleiS3Signer(
      accessKey: accessKey,
      secretKey: secretKey,
      securityToken: securityToken,
    );

    Future<UploadHttpResponse> request({
      required String method,
      Map<String, String> query = const {},
      String? body,
      int? start,
      int? end,
    }) async {
      io.cancelToken.throwIfCancelled();
      final control = start == null;
      final stamp = formatUtcStamp(_clock());
      final contentHash = control
          ? sha256.convert(utf8.encode(body ?? '')).toString()
          : await io.digest('SHA-256', start: start, end: end);
      final signed = signer.sign(
        method: method,
        origin: origin,
        path: path,
        query: query,
        host: finalHost,
        stamp: stamp,
        contentHash: contentHash,
        contentType: control ? 'application/xml' : source.mimeType,
      );
      return _sendWithRetry(
        url: signed.url,
        method: method,
        headers: signed.headers,
        controlBody: control ? utf8.encode(body ?? '') : null,
        start: start,
        end: end,
        retries: control ? 0 : 1,
      );
    }

    final partSize = max(minPartSize, (source.size + 8999) ~/ 9000);
    if (source.size <= partSize) {
      final response = await request(method: 'PUT', start: 0, end: source.size);
      if (!_success(response)) {
        throw UploadException('网盘上传服务返回错误（HTTP ${response.statusCode}）');
      }
      return;
    }

    final init = await request(method: 'POST', query: const {'uploads': ''});
    if (!_success(init)) {
      throw UploadException('网盘无法创建分段上传（HTTP ${init.statusCode}）');
    }
    final uploadId = xmlValue(init.text, 'UploadId');
    if (uploadId.isEmpty) {
      throw const UploadException('网盘未创建分段上传任务');
    }

    var completed = false;
    try {
      final etags = <String>[];
      var offset = 0;
      while (offset < source.size) {
        io.cancelToken.throwIfCancelled();
        final stop = min(source.size, offset + partSize);
        final partNumber = etags.length + 1;
        final response = await request(
          method: 'PUT',
          query: {'partNumber': '$partNumber', 'uploadId': uploadId},
          start: offset,
          end: stop,
        );
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw UploadException('文件上传失败（HTTP ${response.statusCode}）');
        }
        final etag = (response.headers['etag'] ?? '').trim();
        if (etag.isEmpty) {
          throw const UploadException('网盘未确认上传分段');
        }
        etags.add(etag);
        offset = stop;
      }

      io.progress(UploadPhase.finishing, source.size);
      final complete = await request(
        method: 'POST',
        query: {'uploadId': uploadId},
        body: completeXml(etags),
      );
      if (!_success(complete)) {
        throw UploadException('网盘未完成分段合并（HTTP ${complete.statusCode}）');
      }
      completed = true;
    } finally {
      if (!completed && !io.cancelToken.isCancelled) {
        // 与 Kotlin 一致：失败时尽力清理未完成的分段任务，不覆盖原异常。
        try {
          await request(method: 'DELETE', query: {'uploadId': uploadId});
        } catch (_) {}
      }
    }
  }

  Future<UploadHttpResponse> _sendWithRetry({
    required String url,
    required String method,
    required Map<String, String> headers,
    required List<int>? controlBody,
    required int? start,
    required int? end,
    required int retries,
  }) async {
    var attempt = 0;
    while (true) {
      io.cancelToken.throwIfCancelled();
      try {
        return await _http.send(
          method: method,
          url: url,
          headers: headers,
          body: controlBody != null
              ? Stream<List<int>>.value(controlBody)
              : io.open(start: start!, end: end),
          contentLength: controlBody?.length ?? (end! - start!),
          cancelToken: io.cancelToken,
          onSent: controlBody != null
              ? null
              : (sent) => io.progress(UploadPhase.uploading, start! + sent),
        );
      } on UploadException catch (error) {
        if (error.cancelled || io.cancelToken.isCancelled) {
          throw const UploadException('已取消上传', cancelled: true);
        }
        if (attempt >= retries) rethrow;
        attempt++;
        await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
      }
    }
  }

  static bool _success(UploadHttpResponse response) =>
      response.statusCode >= 200 &&
      response.statusCode < 300 &&
      !xmlError(response.text);

  /// Kotlin `SimpleDateFormat("yyyyMMdd'T'HHmmss'Z'", Locale.US)`（UTC）。
  static String formatUtcStamp(DateTime time) {
    final utc = time.toUtc();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${utc.year.toString().padLeft(4, '0')}'
        '${two(utc.month)}${two(utc.day)}T'
        '${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
  }

  static bool xmlError(String xml) =>
      RegExp(r'<(?:[\w-]+:)?Error(?:\s|>)').hasMatch(xml);

  static String xmlValue(String xml, String tag) {
    final match = RegExp('<$tag>([\\s\\S]*?)</$tag>').firstMatch(xml);
    if (match == null) return '';
    var value = match.group(1) ?? '';
    value = value
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
    return value.replaceAll('&amp;', '&');
  }

  static String xmlEscape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String completeXml(List<String> etags) {
    final buffer = StringBuffer('<CompleteMultipartUpload>');
    for (var i = 0; i < etags.length; i++) {
      buffer
        ..write('<Part><PartNumber>${i + 1}</PartNumber><ETag>')
        ..write(xmlEscape(etags[i]))
        ..write('</ETag></Part>');
    }
    buffer.write('</CompleteMultipartUpload>');
    return buffer.toString();
  }
}
