/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/cloud/quark_drive_provider.dart';
import 'package:yunx/data/cloud/uc_drive_provider.dart';
import 'package:yunx/data/network/quark_upload.dart';
import 'package:yunx/data/upload/upload_http.dart';
import 'package:yunx/data/upload/upload_io.dart';
import 'package:yunx/data/upload/upload_models.dart';

class _PostCall {
  _PostCall(this.url, this.body);

  final String url;
  final Map<String, dynamic> body;
}

class _SentRequest {
  _SentRequest({
    required this.method,
    required this.url,
    required this.headers,
    required this.body,
    required this.contentLength,
  });

  final String method;
  final String url;
  final Map<String, String> headers;
  final List<int> body;
  final int? contentLength;
}

/// 不碰真实网络：消费 PUT/POST 的流，返回预设响应。
class _FakeHttp extends UploadHttp {
  _FakeHttp({this.statusCode = 200});

  final int statusCode;
  final List<_SentRequest> requests = [];

  @override
  Future<UploadHttpResponse> send({
    required String method,
    required String url,
    Map<String, String> headers = const {},
    Stream<List<int>>? body,
    int? contentLength,
    required UploadCancelToken cancelToken,
    void Function(int sent)? onSent,
  }) async {
    final bytes = <int>[];
    if (body != null) {
      await for (final chunk in body) {
        bytes.addAll(chunk);
        onSent?.call(bytes.length);
      }
    }
    requests.add(
      _SentRequest(
        method: method,
        url: url,
        headers: Map<String, String>.from(headers),
        body: bytes,
        contentLength: contentLength,
      ),
    );
    final part = Uri.parse(url).queryParameters['partNumber'];
    return UploadHttpResponse(
      statusCode: statusCode,
      body: Uint8List(0),
      headers: {'etag': '"etag-$part"'},
    );
  }
}

void main() {
  group('协议纯函数', () {
    test('业务 URL / 对象键编码', () {
      expect(
        QuarkUpload.apiUrl(
          apiBase: 'https://drive-pc.quark.cn',
          product: 'ucpro',
          path: 'file/upload/pre',
        ),
        'https://drive-pc.quark.cn/1/clouddrive/file/upload/pre'
        '?pr=ucpro&fr=pc',
      );
      expect(
        QuarkUpload.encodeObjectPath('目录/文件 name+~.bin'),
        '%E7%9B%AE%E5%BD%95/'
        '%E6%96%87%E4%BB%B6%20name%2B%7E.bin',
      );
      // Java URLEncoder 保留 *，空格经 replace("+", "%20") 后是 %20
      expect(QuarkUpload.encodeObjectPath('a*b c'), 'a*b%20c');
    });

    test('HTTP 日期为 GMT RFC1123', () {
      expect(
        QuarkUpload.httpDate(DateTime.utc(2026, 11, 28, 15, 52, 2)),
        'Sat, 28 Nov 2026 15:52:02 GMT',
      );
    });

    test('分片规划与服务端 part_size', () {
      expect(QuarkUpload.partSizeOf(null), 8 * 1024 * 1024);
      expect(QuarkUpload.partSizeOf({'part_size': 4}), 4);
      expect(QuarkUpload.partSizeOf({'part_size': 0}), 8 * 1024 * 1024);
      expect(QuarkUpload.partSizeOf({'part_size': '5'}), 5);

      final small = QuarkUpload.partPlan(size: 10, declaredPartSize: 4);
      expect(small.partSize, 4);
      expect(small.count, 3);

      final fallback = QuarkUpload.partPlan(
        size: 20 * 1024 * 1024 + 1,
        declaredPartSize: 0,
      );
      expect(fallback.partSize, 8 * 1024 * 1024);
      expect(fallback.count, 3);
    });

    test('OSS 签名串与合并 XML', () {
      const date = 'Sat, 28 Nov 2026 15:52:02 GMT';
      expect(
        QuarkUpload.partAuthMeta(
          contentType: 'application/octet-stream',
          date: date,
          bucket: 'bucket',
          objectKey: 'dir/object.bin',
          uploadId: 'upload-1',
          partNumber: 1,
        ),
        'PUT\n\napplication/octet-stream\n$date\n'
        'x-oss-date:$date\n'
        'x-oss-user-agent:${QuarkUpload.ossAgent}\n'
        '/bucket/dir/object.bin?partNumber=1&uploadId=upload-1',
      );
      expect(
        QuarkUpload.completeAuthMeta(
          contentMd5: 'md5',
          date: date,
          callback: 'cb',
          bucket: 'bucket',
          objectKey: 'dir/object.bin',
          uploadId: 'upload-1',
        ),
        'POST\nmd5\napplication/xml\n$date\n'
        'x-oss-callback:cb\n'
        'x-oss-date:$date\n'
        'x-oss-user-agent:${QuarkUpload.ossAgent}\n'
        '/bucket/dir/object.bin?uploadId=upload-1',
      );
      expect(
        QuarkUpload.completeXml(['"etag-1"', 'a&b']),
        '<CompleteMultipartUpload>'
        '<Part><PartNumber>1</PartNumber>'
        '<ETag>&quot;etag-1&quot;</ETag></Part>'
        '<Part><PartNumber>2</PartNumber>'
        '<ETag>a&amp;b</ETag></Part>'
        '</CompleteMultipartUpload>',
      );
    });

    test('识别 OSS 错误 XML', () {
      expect(QuarkUpload.xmlError('<Error><Code>X</Code></Error>'), isTrue);
      expect(QuarkUpload.xmlError('<oss:Error xmlns:oss="x">'), isTrue);
      expect(
        QuarkUpload.xmlError(
          '<CompleteMultipartUpload></CompleteMultipartUpload>',
        ),
        isFalse,
      );
    });
  });

  test('空文件直接报中文错误，不发请求', () async {
    final source = UploadSource(
      path: '/nonexistent/empty.bin',
      name: 'empty.bin',
      size: 0,
      mimeType: 'application/octet-stream',
    );
    final io = UploadIo(
      source: source,
      cancelToken: UploadCancelToken(),
      onProgress: (_, _) {},
    );
    final upload = QuarkUpload(
      apiBase: 'https://drive-pc.quark.cn',
      product: 'ucpro',
      origin: 'https://pan.quark.cn',
      userAgent: 'ua',
      post: (_, _) async => throw StateError('不应发请求'),
    );
    await expectLater(
      upload.upload(io: io, source: source, parentFid: '0'),
      throwsA(
        isA<UploadException>().having(
          (e) => e.message,
          'message',
          '网盘不支持上传空文件',
        ),
      ),
    );
  });

  test('夸克/UC Provider 声明支持上传', () {
    final quark = QuarkDriveProvider();
    final uc = UCDriveProvider();
    addTearDown(quark.dispose);
    addTearDown(uc.dispose);
    expect(quark.supportsUpload, isTrue);
    expect(uc.supportsUpload, isTrue);
  });

  test('完整上传流程：预请求、分片签名、合并、finish', () async {
    final bytes = <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
    final tempDir = await Directory.systemTemp.createTemp('yunx_quark_upload_');
    addTearDown(() => tempDir.delete(recursive: true));
    final file = File('${tempDir.path}/upload.bin');
    await file.writeAsBytes(bytes);

    final postCalls = <_PostCall>[];
    var authCount = 0;
    Future<Map<String, dynamic>> post(
      String url,
      Map<String, dynamic> body,
    ) async {
      postCalls.add(_PostCall(url, body));
      if (url.contains('file/upload/pre')) {
        return <String, dynamic>{
          'task_id': 'task-1',
          'bucket': 'bucket',
          'obj_key': 'dir/对象.bin',
          'upload_id': 'upload-1',
          'upload_url': 'https://oss-cn-hangzhou.aliyuncs.com',
          'metadata': {'part_size': 4},
          'auth_info': {'auth_key': 'info'},
          'callback': {
            'callbackUrl': 'https://callback.example/x',
            'callbackBody': 'bucket=bucket',
          },
        };
      }
      if (url.contains('file/update/hash')) {
        return <String, dynamic>{'finish': false};
      }
      if (url.contains('file/upload/auth')) {
        authCount++;
        return <String, dynamic>{'auth_key': 'auth-key-$authCount'};
      }
      if (url.contains('file/upload/finish')) {
        return <String, dynamic>{};
      }
      throw StateError('意外的 POST：$url');
    }

    final http = _FakeHttp();
    final progress = <String>[];
    final source = UploadSource(
      path: file.path,
      name: '测试 文件.bin',
      size: bytes.length,
      mimeType: 'application/octet-stream',
    );
    final io = UploadIo(
      source: source,
      cancelToken: UploadCancelToken(),
      onProgress: (phase, sent) => progress.add('${phase.name}:$sent'),
    );
    final upload = QuarkUpload(
      apiBase: 'https://drive-pc.quark.cn',
      product: 'ucpro',
      origin: 'https://pan.quark.cn',
      userAgent: 'test-ua',
      post: post,
      http: http,
    );

    await upload.upload(io: io, source: source, parentFid: 'parent-fid');

    // 预请求 / hash / 3 个分片授权 + 合并授权 / finish
    expect(postCalls.length, 7);
    final pre = postCalls[0].body;
    expect(pre['ccp_hash_update'], isTrue);
    expect(pre['dir_name'], '');
    expect(pre['file_name'], '测试 文件.bin');
    expect(pre['format_type'], 'application/octet-stream');
    expect(pre['pdir_fid'], 'parent-fid');
    expect(pre['size'], bytes.length);
    expect(pre['same_path_reuse'], isFalse);
    expect(pre['l_created_at'], isA<int>());
    expect(pre['l_created_at'], pre['l_updated_at']);

    final hash = postCalls[1].body;
    expect(hash['md5'], md5.convert(bytes).toString());
    expect(hash['sha1'], sha1.convert(bytes).toString());
    expect(hash['task_id'], 'task-1');

    final puts = http.requests.where((r) => r.method == 'PUT').toList();
    final merge = http.requests.singleWhere((r) => r.method == 'POST');
    expect(puts.length, 3);
    expect(puts.map((r) => r.body).expand((e) => e).toList(), bytes);
    for (var index = 0; index < puts.length; index++) {
      final put = puts[index];
      expect(
        put.url,
        'https://bucket.oss-cn-hangzhou.aliyuncs.com/'
        'dir/%E5%AF%B9%E8%B1%A1.bin'
        '?partNumber=${index + 1}&uploadId=upload-1',
      );
      expect(put.headers['Authorization'], 'auth-key-${index + 1}');
      expect(put.headers['Referer'], 'https://pan.quark.cn/');
      expect(put.headers['User-Agent'], 'test-ua');
      expect(put.headers['Content-Type'], 'application/octet-stream');
      expect(put.headers['x-oss-user-agent'], QuarkUpload.ossAgent);
      expect(put.contentLength, put.body.length);
    }

    final authCalls = postCalls
        .where((call) => call.url.contains('file/upload/auth'))
        .toList();
    expect(authCalls.length, 4);
    for (var index = 0; index < 3; index++) {
      expect(authCalls[index].body['task_id'], 'task-1');
      expect(authCalls[index].body['auth_info'], {'auth_key': 'info'});
      expect(
        authCalls[index].body['auth_meta'],
        contains('x-oss-date:${puts[index].headers['x-oss-date']}'),
      );
    }

    final xml = QuarkUpload.completeXml([
      for (var i = 1; i <= 3; i++) '"etag-$i"',
    ]);
    final xmlBytes = utf8.encode(xml);
    final contentMd5 = base64Encode(md5.convert(xmlBytes).bytes);
    final callbackJson = jsonEncode({
      'callbackUrl': 'https://callback.example/x',
      'callbackBody': 'bucket=bucket',
    });
    final callback = base64Encode(utf8.encode(callbackJson));
    expect(merge.url, '${puts.first.url.split('?').first}?uploadId=upload-1');
    expect(merge.headers['Authorization'], 'auth-key-4');
    expect(merge.headers['Content-MD5'], contentMd5);
    expect(merge.headers['x-oss-callback'], callback);
    expect(merge.headers['Content-Type'], 'application/xml');
    expect(merge.headers['x-oss-user-agent'], QuarkUpload.ossAgent);
    expect(merge.contentLength, xmlBytes.length);
    expect(utf8.decode(merge.body), xml);
    expect(
      authCalls[3].body['auth_meta'],
      contains('x-oss-date:${merge.headers['x-oss-date']}'),
    );

    expect(postCalls.last.body, {'obj_key': 'dir/对象.bin', 'task_id': 'task-1'});
    expect(progress, contains('preparing:0'));
    expect(progress, contains('finishing:10'));
    expect(progress.any((item) => item.startsWith('uploading:')), isTrue);
  });

  test('分片 HTTP 失败时返回中文错误', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'yunx_quark_upload_fail_',
    );
    addTearDown(() => tempDir.delete(recursive: true));
    final file = File('${tempDir.path}/upload.bin');
    await file.writeAsBytes([1, 2, 3]);
    final source = UploadSource(
      path: file.path,
      name: 'a.bin',
      size: 3,
      mimeType: 'application/octet-stream',
    );
    final io = UploadIo(
      source: source,
      cancelToken: UploadCancelToken(),
      onProgress: (_, _) {},
    );
    final upload = QuarkUpload(
      apiBase: 'https://drive-pc.quark.cn',
      product: 'ucpro',
      origin: 'https://pan.quark.cn',
      userAgent: 'ua',
      http: _FakeHttp(statusCode: 500),
      post: (url, body) async {
        if (url.contains('file/upload/pre')) {
          return <String, dynamic>{
            'task_id': 'task-1',
            'bucket': 'bucket',
            'obj_key': 'object.bin',
            'upload_id': 'upload-1',
            'upload_url': 'https://oss.example.com',
            'metadata': {'part_size': 4},
          };
        }
        if (url.contains('file/update/hash')) {
          return <String, dynamic>{'finish': false};
        }
        return <String, dynamic>{'auth_key': 'key'};
      },
    );
    await expectLater(
      upload.upload(io: io, source: source, parentFid: '0'),
      throwsA(
        isA<UploadException>().having(
          (e) => e.message,
          'message',
          '文件上传失败（HTTP 500）',
        ),
      ),
    );
  });
}
