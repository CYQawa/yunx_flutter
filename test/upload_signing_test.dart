/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/network/c139_api.dart';
import 'package:yunx/data/network/pan123_api.dart';

void main() {
  group('C139 分片规划', () {
    const mib = 1024 * 1024;
    const gib = 1024 * mib;

    test('100MiB 以下按 100MiB 分片', () {
      expect(C139Api.uploadPartSize(0), 100 * mib);
      expect(C139Api.uploadPartSize(100 * mib), 100 * mib);
      expect(C139Api.uploadPartCount(0), 1);
      expect(C139Api.uploadPartCount(100 * mib), 1);
      expect(C139Api.uploadPartCount(100 * mib + 1), 2);
    });

    test('30GiB 以内保持 100MiB，超过切 512MiB', () {
      expect(C139Api.uploadPartSize(30 * gib), 100 * mib);
      expect(C139Api.uploadPartCount(30 * gib), 308);
      expect(C139Api.uploadPartSize(30 * gib + 1), 512 * mib);
      expect(C139Api.uploadPartCount(30 * gib + 1), 61);
    });
  });

  group('123 S3 分片规划', () {
    test('至少 8MiB 且不超过 9000 片', () {
      expect(Pan123S3Signing.multipartPartSize(0), 8 * 1024 * 1024);
      expect(Pan123S3Signing.multipartPartSize(75497472000), 8 * 1024 * 1024);
      expect(
        Pan123S3Signing.multipartPartSize(75497472001),
        8 * 1024 * 1024 + 1,
      );
    });
  });

  group('S3 SigV4', () {
    test('与 AWS 文档已知向量一致', () {
      const contentHash =
          'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
      final authorization = Pan123S3Signing.authorization(
        method: 'PUT',
        path: '/bucket/test.txt',
        query: const {'partNumber': '1', 'uploadId': 'abc'},
        headers: const {
          'host': 'bucket.s3.amazonaws.com',
          'x-amz-content-sha256': contentHash,
          'x-amz-date': '20130524T000000Z',
        },
        contentHash: contentHash,
        accessKey: 'AKIAIOSFODNN7EXAMPLE',
        secretKey: 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY',
        region: '123pan',
        stamp: '20130524T000000Z',
      );
      expect(
        authorization,
        'AWS4-HMAC-SHA256 '
        'Credential=AKIAIOSFODNN7EXAMPLE/20130524/123pan/s3/aws4_request, '
        'SignedHeaders=host;x-amz-content-sha256;x-amz-date, '
        'Signature=4ab6699931d3de00367135562969cac637ede8f3b0aab46f7505d8db8ef8476a',
      );
    });

    test('escape 只保留 unreserved 字符', () {
      expect(Pan123S3Signing.escape('a b/c~d'), 'a%20b%2Fc~d');
      expect(
        Pan123S3Signing.canonicalQuery(const {
          'uploadId': 'a b',
          'partNumber': '2',
        }),
        'partNumber=2&uploadId=a%20b',
      );
    });

    test('isoStamp 使用 UTC', () {
      expect(
        Pan123S3Signing.isoStamp(DateTime.utc(2013, 5, 24)),
        '20130524T000000Z',
      );
    });
  });

  group('S3 XML', () {
    test('completeXml 按序号生成并转义 ETag', () {
      expect(
        Pan123S3Signing.completeXml(['abc', 'a&b']),
        '<CompleteMultipartUpload>'
        '<Part><PartNumber>1</PartNumber><ETag>abc</ETag></Part>'
        '<Part><PartNumber>2</PartNumber><ETag>a&amp;b</ETag></Part>'
        '</CompleteMultipartUpload>',
      );
    });

    test('xmlError 只匹配 Error 元素', () {
      expect(Pan123S3Signing.xmlError('<Error><Code>X</Code></Error>'), isTrue);
      expect(Pan123S3Signing.xmlError('<Error>'), isTrue);
      expect(Pan123S3Signing.xmlError('<ErrorResponse/>'), isFalse);
      expect(Pan123S3Signing.xmlError('<ok/>'), isFalse);
    });

    test('xmlValue 取标签并反转义', () {
      expect(
        Pan123S3Signing.xmlValue(
          '<Root><UploadId>abc&amp;d</UploadId></Root>',
          'UploadId',
        ),
        'abc&d',
      );
      expect(Pan123S3Signing.xmlValue('<Root/>', 'UploadId'), '');
    });
  });
}
