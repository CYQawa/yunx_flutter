/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../upload/upload_http.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';

/// 上传接口的 JSON 预请求：返回响应信封里的 `data`。
typedef QuarkUploadPost = Future<Map<String, dynamic>> Function(
  String url,
  Map<String, dynamic> body,
);

/// 夸克 / UC 共用的上传协议（对齐 Android 版 QuarkUpload.kt）。
///
/// 两家的接口路径、签名串与 OSS 授权流程完全一致，只有域名、`pr`、Referer
/// 与 User-Agent 不同。流程：
/// 1. `file/upload/pre` 建任务 → `file/update/hash` 登记 MD5/SHA1（`finish=true` 即秒传）；
/// 2. 逐片算 OSS 待签串 → `file/upload/auth` 换 `auth_key` → 带 `Authorization` PUT 到 OSS；
/// 3. 用 XML 合并分片（带 `x-oss-callback`，让 OSS 回调通知网盘落库）→ `file/upload/finish`。
///
/// ★ 每个请求的 `x-oss-date` 与 auth_meta 里的日期必须**同一次取值**，否则签名对不上；
/// ★ OSS 阶段不带 Cookie（Authorization 已经含全部权限）。
class QuarkUpload {
  QuarkUpload({
    required this.apiBase,
    required this.product,
    required this.origin,
    required this.userAgent,
    required this.post,
    UploadHttp? http,
  }) : _http = http ?? const UploadHttp();

  final String apiBase;
  final String product;
  final String origin;
  final String userAgent;
  final QuarkUploadPost post;
  final UploadHttp _http;

  /// OSS 分片默认 8 MiB；服务端会在 metadata.part_size 里给更精确的值。
  static const int defaultPartSize = 8 * 1024 * 1024;

  /// 签名串里的 x-oss-user-agent 必须与请求头逐字一致（按网页端上传 SDK 的值）。
  static const String ossAgent =
      'aliyun-sdk-js/6.6.1 Chrome 98.0.4758.80 on Windows 10 64-bit';

  Future<void> upload({
    required UploadIo io,
    required UploadSource source,
    required String parentFid,
  }) async {
    if (source.size <= 0) {
      throw const UploadException('网盘不支持上传空文件');
    }
    io.cancelToken.throwIfCancelled();
    io.progress(UploadPhase.preparing, 0);
    final now = DateTime.now().millisecondsSinceEpoch;
    final pre = await post(_url('file/upload/pre'), {
      'ccp_hash_update': true,
      'dir_name': '',
      'file_name': source.name,
      'format_type': source.mimeType,
      'pdir_fid': parentFid,
      'size': source.size,
      'l_created_at': now,
      'l_updated_at': now,
      'same_path_reuse': false,
    });
    io.cancelToken.throwIfCancelled();

    final taskId = _optString(pre, 'task_id');
    if (taskId.trim().isEmpty) {
      throw const UploadException('网盘未返回上传任务');
    }
    final hashResult = await post(_url('file/update/hash'), {
      'md5': await io.digest('MD5'),
      'sha1': await io.digest('SHA-1'),
      'task_id': taskId,
    });
    io.cancelToken.throwIfCancelled();
    if (_optBool(hashResult, 'finish')) {
      // 秒传：服务端已有同内容文件，不用传字节
      io.progress(UploadPhase.finishing, source.size);
      return;
    }

    final bucket = _optString(pre, 'bucket');
    final objectKey = _optString(pre, 'obj_key');
    final uploadId = _optString(pre, 'upload_id');
    final host = _hostOf(_optString(pre, 'upload_url'));
    if (host.trim().isEmpty) {
      throw const UploadException('网盘未返回上传服务器');
    }
    if (bucket.trim().isEmpty ||
        objectKey.trim().isEmpty ||
        uploadId.trim().isEmpty) {
      throw const UploadException('网盘未返回完整上传凭据');
    }
    final bucketHost = host.startsWith('$bucket.') ? host : '$bucket.$host';
    // 对象键按 / 分段编码：OSS 要求每段单独转义，斜杠本身保留
    final objectPath = encodeObjectPath(objectKey);
    final address = 'https://$bucketHost/$objectPath';
    final plan = partPlan(
      size: source.size,
      declaredPartSize: partSizeOf(pre['metadata']),
    );
    final partSize = plan.partSize;
    final count = plan.count;

    Future<String> authorize(String meta) async {
      io.cancelToken.throwIfCancelled();
      final body = <String, dynamic>{'auth_meta': meta, 'task_id': taskId};
      if (pre.containsKey('auth_info')) {
        body['auth_info'] = pre['auth_info'];
      }
      final result = await post(_url('file/upload/auth'), body);
      final key = _optString(result, 'auth_key');
      if (key.trim().isEmpty) {
        throw const UploadException('网盘未签发上传授权');
      }
      return key;
    }

    final etags = <String>[];
    for (var index = 0; index < count; index++) {
      final start = index * partSize;
      final stop = start + partSize < source.size
          ? start + partSize
          : source.size;
      // x-oss-date 与 auth_meta 必须同一次取值
      final date = httpDate();
      final meta = partAuthMeta(
        contentType: source.mimeType,
        date: date,
        bucket: bucket,
        objectKey: objectKey,
        uploadId: uploadId,
        partNumber: index + 1,
      );
      final key = await authorize(meta);
      final response = await _sendPart(
        io: io,
        url: '$address?partNumber=${index + 1}&uploadId=$uploadId',
        start: start,
        end: stop,
        headers: {
          'Authorization': key,
          'Referer': '$origin/',
          'User-Agent': userAgent,
          'Content-Type': source.mimeType,
          'x-oss-date': date,
          'x-oss-user-agent': ossAgent,
        },
      );
      if (!_isSuccessful(response.statusCode)) {
        throw UploadException('文件上传失败（HTTP ${response.statusCode}）');
      }
      final etag = _header(response, 'etag');
      if (etag.trim().isEmpty) {
        throw const UploadException('网盘未确认上传分段');
      }
      etags.add(etag);
    }

    io.cancelToken.throwIfCancelled();
    io.progress(UploadPhase.finishing, source.size);
    final xml = completeXml(etags);
    final xmlBytes = utf8.encode(xml);
    final date = httpDate();
    final contentMd5 = base64Encode(md5.convert(xmlBytes).bytes);
    final callbackValue = pre['callback'];
    if (callbackValue == null) {
      throw const UploadException('网盘未返回上传回调');
    }
    final callback = base64Encode(utf8.encode(_jsonText(callbackValue)));
    final completeMeta = completeAuthMeta(
      contentMd5: contentMd5,
      date: date,
      callback: callback,
      bucket: bucket,
      objectKey: objectKey,
      uploadId: uploadId,
    );
    final merged = await _http.send(
      method: 'POST',
      url: '$address?uploadId=$uploadId',
      headers: {
        'Authorization': await authorize(completeMeta),
        'Content-MD5': contentMd5,
        'Referer': '$origin/',
        'User-Agent': userAgent,
        'Content-Type': 'application/xml',
        'x-oss-callback': callback,
        'x-oss-date': date,
        'x-oss-user-agent': ossAgent,
      },
      body: Stream<List<int>>.value(xmlBytes),
      contentLength: xmlBytes.length,
      cancelToken: io.cancelToken,
    );
    if (!_isSuccessful(merged.statusCode) || xmlError(merged.text)) {
      throw const UploadException('网盘未完成上传分段合并');
    }
    io.cancelToken.throwIfCancelled();
    await post(_url('file/upload/finish'), {
      'obj_key': objectKey,
      'task_id': taskId,
    });
  }

  String _url(String path) =>
      apiUrl(apiBase: apiBase, product: product, path: path);

  /// 与 `send` 一样带一次网络异常重试（写请求默认只重试 1 次，避免重复分片）。
  Future<UploadHttpResponse> _sendPart({
    required UploadIo io,
    required String url,
    required int start,
    required int end,
    required Map<String, String> headers,
  }) async {
    var attempt = 0;
    while (true) {
      io.cancelToken.throwIfCancelled();
      try {
        return await _http.send(
          method: 'PUT',
          url: url,
          headers: headers,
          body: io.open(start: start, end: end),
          contentLength: end - start,
          cancelToken: io.cancelToken,
          onSent: (sent) => io.progress(UploadPhase.uploading, start + sent),
        );
      } on UploadException catch (e) {
        if (e.cancelled || io.cancelToken.isCancelled) {
          throw const UploadException('已取消上传', cancelled: true);
        }
        if (attempt >= 1) rethrow;
        attempt++;
        await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
      }
    }
  }

  // ---------- 纯函数：路径 / 签名串 / 分片规划（便于单元测试） ----------

  /// 业务接口地址：`{apiBase}/1/clouddrive/{path}?pr={product}&fr=pc`。
  static String apiUrl({
    required String apiBase,
    required String product,
    required String path,
  }) => '$apiBase/1/clouddrive/$path?pr=$product&fr=pc';

  /// 对象键按 `/` 分段做 URL 编码（与 Java `URLEncoder` 一致：空格 → `%20`）。
  static String encodeObjectPath(String objectKey) =>
      objectKey.split('/').map(_encodeComponent).join('/');

  /// OSS 分片 PUT 的 V1 待签串。
  static String partAuthMeta({
    required String contentType,
    required String date,
    required String bucket,
    required String objectKey,
    required String uploadId,
    required int partNumber,
  }) =>
      'PUT\n\n$contentType\n$date\n'
      'x-oss-date:$date\nx-oss-user-agent:$ossAgent\n'
      '/$bucket/$objectKey?partNumber=$partNumber&uploadId=$uploadId';

  /// OSS 合并 POST 的 V1 待签串。
  static String completeAuthMeta({
    required String contentMd5,
    required String date,
    required String callback,
    required String bucket,
    required String objectKey,
    required String uploadId,
  }) =>
      'POST\n$contentMd5\napplication/xml\n$date\n'
      'x-oss-callback:$callback\nx-oss-date:$date\nx-oss-user-agent:$ossAgent\n'
      '/$bucket/$objectKey?uploadId=$uploadId';

  /// 分片合并请求体。
  static String completeXml(List<String> etags) {
    final buffer = StringBuffer('<CompleteMultipartUpload>');
    for (var index = 0; index < etags.length; index++) {
      buffer
        ..write('<Part><PartNumber>')
        ..write(index + 1)
        ..write('</PartNumber><ETag>')
        ..write(_xmlEscape(etags[index]))
        ..write('</ETag></Part>');
    }
    buffer.write('</CompleteMultipartUpload>');
    return buffer.toString();
  }

  /// OSS/S3 的错误响应都是 XML `<Error>`（可能带命名空间前缀）。
  static bool xmlError(String body) =>
      RegExp(r'<(?:[\w-]+:)?Error(?:\s|>)').hasMatch(body);

  /// HTTP 日期（OSS V1 用的 `Date` 头，必须是 GMT 的 RFC 1123 格式）。
  static String httpDate([DateTime? time]) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final utc = (time ?? DateTime.now()).toUtc();
    final day = utc.day.toString().padLeft(2, '0');
    final hour = utc.hour.toString().padLeft(2, '0');
    final minute = utc.minute.toString().padLeft(2, '0');
    final second = utc.second.toString().padLeft(2, '0');
    return '${weekdays[utc.weekday - 1]}, $day '
        '${months[utc.month - 1]} ${utc.year} '
        '$hour:$minute:$second GMT';
  }

  /// 服务端 `metadata.part_size`；缺省或非正数时回落到 8 MiB。
  static int partSizeOf(Object? metadata) {
    if (metadata is Map) {
      final value = metadata['part_size'];
      final declared = value is num
          ? value.toInt()
          : int.tryParse('${value ?? ''}');
      if (declared != null && declared > 0) return declared;
    }
    return defaultPartSize;
  }

  /// 分片规划：段数与每段大小（至少 1 段）。
  static ({int partSize, int count}) partPlan({
    required int size,
    required int declaredPartSize,
  }) {
    final partSize = declaredPartSize > 0 ? declaredPartSize : defaultPartSize;
    final count = size <= 0 ? 1 : (size + partSize - 1) ~/ partSize;
    return (partSize: partSize, count: count);
  }

  static String _optString(Map<String, dynamic> json, String key) {
    final value = json[key];
    return value == null ? '' : '$value';
  }

  static bool _optBool(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is bool) return value;
    if (value is String) return value.toLowerCase() == 'true';
    return false;
  }

  static String _hostOf(String value) {
    if (value.isEmpty) return '';
    try {
      return Uri.parse(value).host;
    } on FormatException {
      return '';
    }
  }

  static String _header(UploadHttpResponse response, String name) =>
      response.headers[name.toLowerCase()] ?? '';

  static bool _isSuccessful(int statusCode) =>
      statusCode >= 200 && statusCode < 300;

  static String _jsonText(Object? value) {
    if (value is String) return value;
    if (value is Map || value is List) return jsonEncode(value);
    return '$value';
  }

  /// 与 Java `URLEncoder.encode(value, "UTF-8")` 对齐：只保留
  /// `A-Z a-z 0-9 . - * _`，其余按 UTF-8 字节转 `%XX`（空格由调用方转成 `%20`）。
  static String _encodeComponent(String value) {
    final buffer = StringBuffer();
    for (final byte in utf8.encode(value)) {
      final code = byte & 0xFF;
      final safe =
          (code >= 0x30 && code <= 0x39) ||
          (code >= 0x41 && code <= 0x5A) ||
          (code >= 0x61 && code <= 0x7A) ||
          code == 0x2E ||
          code == 0x2D ||
          code == 0x2A ||
          code == 0x5F;
      if (safe) {
        buffer.writeCharCode(code);
      } else {
        buffer
          ..write('%')
          ..write(code.toRadixString(16).toUpperCase().padLeft(2, '0'));
      }
    }
    return buffer.toString();
  }

  static String _xmlEscape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
