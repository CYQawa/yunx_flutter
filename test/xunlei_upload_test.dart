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

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/cloud/xunlei_drive_provider.dart';
import 'package:yunx/data/network/xunlei_api.dart';
import 'package:yunx/data/network/xunlei_upload.dart';
import 'package:yunx/data/upload/upload_io.dart';
import 'package:yunx/data/upload/upload_models.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object payload) => ResponseBody.fromString(
  jsonEncode(payload),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

Dio _dioWith(_FakeAdapter adapter) {
  final dio = Dio(
    BaseOptions(responseType: ResponseType.plain, validateStatus: (_) => true),
  );
  dio.httpClientAdapter = adapter;
  return dio;
}

String? _header(RequestOptions options, String name) {
  for (final entry in options.headers.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) {
      return '${entry.value}';
    }
  }
  return null;
}

class _Fixture {
  const _Fixture(this.dir, this.source, this.progress);

  final Directory dir;
  final UploadSource source;
  final List<(UploadPhase, int)> progress;
}

_Fixture _fixture({String content = 'hello world'}) {
  final dir = Directory.systemTemp.createTempSync('yunx_xunlei_upload_');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  final bytes = utf8.encode(content);
  final file = File('${dir.path}/hello world.bin')..writeAsBytesSync(bytes);
  return _Fixture(
    dir,
    UploadSource(
      path: file.path,
      name: 'hello world.bin',
      size: bytes.length,
      mimeType: 'application/octet-stream',
    ),
    [],
  );
}

UploadIo _io(_Fixture fixture, {UploadCancelToken? token}) => UploadIo(
  source: fixture.source,
  cancelToken: token ?? UploadCancelToken(),
  onProgress: (phase, sent) => fixture.progress.add((phase, sent)),
);

Account _account() => Account(
  id: 'xunlei:1',
  platform: 'xunlei',
  nickname: '迅雷用户',
  remark: '',
  isPrimary: true,
  kind: CredentialKind.token,
  credential: const {
    'accessToken': 'xl-token',
    'deviceId': 'device-1',
    'captchaToken': 'captcha-1',
    'userId': 'user-1',
  },
  status: AccountStatus.active,
  updatedAt: DateTime(2026),
);

void main() {
  group('XunleiUploadPlan', () {
    test('分块大小按 Kotlin 规则翻倍且封顶 2 MiB', () {
      const mib = 1024 * 1024;
      expect(XunleiUploadPlan.blockSize(1), 0x40000);
      // Kotlin 用整数除法：只有 size / blockSize > 512（即 >= 513 块）
      // 才会翻倍，恰好 512 块时仍保持当前块大小。
      expect(XunleiUploadPlan.blockSize(0x40000 * 0x200), 0x40000);
      expect(XunleiUploadPlan.blockSize(0x40000 * 0x201), 0x80000);
      expect(XunleiUploadPlan.blockSize(0x80000 * 0x201), 0x100000);
      expect(XunleiUploadPlan.blockSize(0x100000 * 0x201), 0x200000);
      expect(XunleiUploadPlan.blockSize(10 * 1024 * mib), 0x200000);
    });

    test('块区间覆盖整个文件且最后一块截断', () {
      expect(XunleiUploadPlan.blockRanges(0), [(0, 0)]);
      expect(XunleiUploadPlan.blockRanges(1), [(0, 1)]);
      expect(XunleiUploadPlan.blockRanges(3 * 0x40000), [
        (0, 0x40000),
        (0x40000, 0x80000),
        (0x80000, 0xC0000),
      ]);

      // 513 个 256 KiB 块会先触发翻倍到 512 KiB，再按 512 KiB 切成 257 块。
      final size = 0x40000 * 0x201;
      final ranges = XunleiUploadPlan.blockRanges(size);
      expect(ranges.length, 257);
      expect(ranges.first, (0, 0x80000));
      expect(ranges.last.$2, size);
      for (var i = 1; i < ranges.length; i++) {
        expect(ranges[i].$1, ranges[i - 1].$2);
      }
    });

    test('gcid 是拼接原始 SHA-1 后再 SHA-1 的大写十六进制', () {
      expect(
        XunleiUploadPlan.gcidFromHex([
          '2aae6c35c94fcfb415dbe95f408b9ce91ee846ed',
        ]),
        '67BECF85308ACF0261750DA1075681EE5C412F05',
      );
      expect(
        XunleiUploadPlan.gcidFromHex([
          '86f7e437faa5a7fce15d1ddcb9eaeaea377667b8',
          'e9d71f5ee7c92d6dc9e92ffdad17b8bd49418f98',
        ]),
        '0056540AC6237D0263DD0FAA45C71C73BC480F34',
      );
    });

    test('precreate 字段与 Kotlin JSONObject 顺序一致', () {
      final body = XunleiUploadPlan.precreateBody(
        parentId: 'parent-1',
        name: 'a.bin',
        size: 11,
        gcid: '67BECF85308ACF0261750DA1075681EE5C412F05',
      );
      expect(
        body,
        '{"kind":"drive#file","parent_id":"parent-1","name":"a.bin",'
        '"size":11,"hash":"67BECF85308ACF0261750DA1075681EE5C412F05",'
        '"upload_type":"UPLOAD_TYPE_RESUMABLE","space":""}',
      );
    });
  });

  group('XunleiS3Signer', () {
    test('SigV4 签名与 canonical query 编码', () {
      const contentHash =
          'b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9';
      final signed =
          const XunleiS3Signer(
            accessKey: 'AKIDEXAMPLE',
            secretKey: 'SECRETKEYEXAMPLE',
            securityToken: 'TOKEN123',
          ).sign(
            method: 'PUT',
            origin: 'https://my-bucket.s3.example.com',
            path: '/folder/%E6%B5%8B%E8%AF%95%20a.bin',
            query: {'partNumber': '2', 'uploadId': 'UPLOAD+ID/1'},
            host: 'my-bucket.s3.example.com',
            stamp: '20261128T080000Z',
            contentHash: contentHash,
            contentType: 'application/octet-stream',
          );
      expect(
        signed.url,
        'https://my-bucket.s3.example.com/folder/'
        '%E6%B5%8B%E8%AF%95%20a.bin'
        '?partNumber=2&uploadId=UPLOAD%2BID%2F1',
      );
      expect(
        signed.headers['Authorization'],
        'AWS4-HMAC-SHA256 '
        'Credential=AKIDEXAMPLE/20261128/xunlei/s3/aws4_request, '
        'SignedHeaders=host;x-amz-content-sha256;x-amz-date;'
        'x-amz-security-token, '
        'Signature=08455c11f19b6d036a9749b318b2d57aa859aba1a5225f037cd9ec56c1d0bff7',
      );
      expect(signed.headers['Host'], 'my-bucket.s3.example.com');
      expect(signed.headers['Content-Type'], 'application/octet-stream');
    });

    test('URL 编码与时间戳', () {
      expect(
        XunleiS3Signer.escapeUriComponent('测试 a/b~._-'),
        '%E6%B5%8B%E8%AF%95%20a%2Fb~._-',
      );
      expect(
        XunleiS3Uploader.formatUtcStamp(DateTime.utc(2026, 11, 28, 8, 0, 0)),
        '20261128T080000Z',
      );
    });
  });

  group('XunleiS3Uploader XML', () {
    test('错误识别、UploadId 提取与 CompleteMultipartUpload', () {
      expect(
        XunleiS3Uploader.xmlError('<Error><Code>X</Code></Error>'),
        isTrue,
      );
      expect(XunleiS3Uploader.xmlError('<ns:Error>'), isTrue);
      expect(XunleiS3Uploader.xmlError('<ErrorResponse>'), isFalse);
      expect(
        XunleiS3Uploader.xmlValue(
          '<InitiateMultipartUploadResult><UploadId>abc&amp;1</UploadId>'
              '</InitiateMultipartUploadResult>',
          'UploadId',
        ),
        'abc&1',
      );
      expect(
        XunleiS3Uploader.completeXml(['etag-1', '"etag&2"']),
        '<CompleteMultipartUpload>'
        '<Part><PartNumber>1</PartNumber><ETag>etag-1</ETag></Part>'
        '<Part><PartNumber>2</PartNumber><ETag>&quot;etag&amp;2&quot;</ETag>'
        '</Part></CompleteMultipartUpload>',
      );
    });
  });

  test('provider 上传：预创建字段、gcid、凭证与阶段', () async {
    final adapter = _FakeAdapter(
      (options) => _json({
        'id': 'file-1',
        'resumable': {'params': <String, dynamic>{}},
      }),
    );
    final provider = XunleiDriveProvider(
      api: XunleiApi(dio: _dioWith(adapter)),
    );
    final fixture = _fixture();

    await provider.uploadFile(
      account: _account(),
      parentFid: 'parent-1',
      parentPath: const [],
      source: fixture.source,
      io: _io(fixture),
    );

    expect(provider.supportsUpload, isTrue);
    expect(adapter.requests, hasLength(1));
    final options = adapter.requests.single;
    expect(options.method, 'POST');
    expect(options.uri.toString(), 'https://api-pan.xunlei.com/drive/v1/files');
    expect(_header(options, 'Authorization'), 'Bearer xl-token');
    expect(_header(options, 'X-Device-Id'), 'device-1');
    expect(_header(options, 'X-Captcha-Token'), 'captcha-1');

    final body = jsonDecode('${options.data}') as Map<String, dynamic>;
    expect(body, {
      'kind': 'drive#file',
      'parent_id': 'parent-1',
      'name': 'hello world.bin',
      'size': 11,
      'hash': '67BECF85308ACF0261750DA1075681EE5C412F05',
      'upload_type': 'UPLOAD_TYPE_RESUMABLE',
      'space': '',
    });
    expect(fixture.progress.first, (UploadPhase.preparing, 0));
    expect(fixture.progress.last, (UploadPhase.finishing, 11));
  });

  test('空文件与已取消在上传前直接失败', () async {
    final provider = XunleiDriveProvider(api: XunleiApi());

    final emptyIo = UploadIo(
      source: const UploadSource(
        path: '/definitely/not/here',
        name: 'empty.bin',
        size: 0,
        mimeType: 'application/octet-stream',
      ),
      cancelToken: UploadCancelToken(),
      onProgress: (_, _) {},
    );
    await expectLater(
      provider.uploadFile(
        account: _account(),
        parentFid: 'parent-1',
        parentPath: const [],
        source: emptyIo.source,
        io: emptyIo,
      ),
      throwsA(
        isA<UploadException>().having(
          (error) => error.message,
          'message',
          '迅雷云盘不支持上传空文件',
        ),
      ),
    );

    final token = UploadCancelToken()..cancel();
    final cancelledIo = UploadIo(
      source: const UploadSource(
        path: '/definitely/not/here',
        name: 'cancelled.bin',
        size: 1,
        mimeType: 'application/octet-stream',
      ),
      cancelToken: token,
      onProgress: (_, _) {},
    );
    await expectLater(
      provider.uploadFile(
        account: _account(),
        parentFid: 'parent-1',
        parentPath: const [],
        source: cancelledIo.source,
        io: cancelledIo,
      ),
      throwsA(
        isA<UploadException>().having(
          (error) => error.cancelled,
          'cancelled',
          isTrue,
        ),
      ),
    );
  });
}
