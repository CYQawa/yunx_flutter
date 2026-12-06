/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/log/log_redactor.dart';
import 'package:yunx/data/network/network_logging.dart';

void main() {
  group('网盘请求日志脱敏', () {
    test('Cookie 与敏感请求头只保留字段名', () {
      expect(
        LogRedactor.cookie('a=1; b=2; malformed'),
        'a=***; b=***; malformed',
      );
      expect(
        LogRedactor.headers({
          'Cookie': 'a=1; b=2',
          'Authorization': 'Bearer secret',
          'User-Agent': 'YunX',
        }),
        contains('cookie=a=***; b=***'),
      );
      expect(
        LogRedactor.headers({'Authorization': 'Bearer secret'}),
        'authorization=***',
      );
    });

    test('URL 保留结构，只替换敏感查询参数', () {
      final result = LogRedactor.url(
        'https://pan.example.com/api/list?token=abc&foo=bar&stoken=xyz',
      );
      expect(result, contains('pan.example.com'));
      expect(result, contains('foo=bar'));
      expect(result, isNot(contains('abc')));
      expect(result, isNot(contains('xyz')));
      expect(result, contains('token=***'));
    });

    test('JSON 响应里的 cookie/token 字段被替换', () {
      final text = LogRedactor.body({
        'code': 0,
        'cookie': 'a=1; b=2',
        'data': {'token': 'secret-token', 'name': '文件.txt'},
      });
      expect(text, contains('"cookie":"***"'));
      expect(text, contains('"token":"***"'));
      expect(text, isNot(contains('secret-token')));
      expect(text, contains('文件.txt'));
    });
  });

  group('网盘业务失败判断', () {
    test('识别常见失败信封', () {
      expect(
        DriveNetworkLogInterceptor.isBusinessFailure({'code': 0}),
        isFalse,
      );
      expect(
        DriveNetworkLogInterceptor.isBusinessFailure({'code': 200}),
        isFalse,
      );
      expect(
        DriveNetworkLogInterceptor.isBusinessFailure({'code': 400}),
        isTrue,
      );
      expect(
        DriveNetworkLogInterceptor.isBusinessFailure({'errno': -6}),
        isTrue,
      );
      expect(
        DriveNetworkLogInterceptor.isBusinessFailure({'resultCode': 400}),
        isTrue,
      );
      expect(
        DriveNetworkLogInterceptor.isBusinessFailure({
          'status': 500,
          'message': '服务端错误',
        }),
        isTrue,
      );
      expect(
        DriveNetworkLogInterceptor.isBusinessFailure({'success': false}),
        isTrue,
      );
      expect(
        DriveNetworkLogInterceptor.isBusinessFailure({
          'state': false,
          'message': '上传失败',
        }),
        isTrue,
      );
      expect(
        DriveNetworkLogInterceptor.isBusinessFailure({'state': false}),
        isFalse,
      );
      expect(DriveNetworkLogInterceptor.isBusinessFailure('ok'), isFalse);
    });
  });
}
