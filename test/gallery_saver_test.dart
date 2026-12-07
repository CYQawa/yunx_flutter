/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/system/gallery_saver.dart';
import 'package:yunx/data/system/permissions_client.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.bytes);

  final Uint8List bytes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(
    bytes,
    200,
    headers: {
      Headers.contentTypeHeader: ['image/webp'],
    },
  );

  @override
  void close({bool force = false}) {}
}

class _FakePermissions extends PermissionsClient {
  const _FakePermissions();

  @override
  Future<void> requestStorage() async {}

  @override
  Future<PermissionSnapshot> status() async =>
      const PermissionSnapshot.fallback();
}

// 最小 WebP 头：RIFF....WEBP，用于让保存层识别图片格式。
final Uint8List _webp = Uint8List.fromList([
  0x52,
  0x49,
  0x46,
  0x46,
  0x04,
  0x00,
  0x00,
  0x00,
  0x57,
  0x45,
  0x42,
  0x50,
  0x56,
  0x50,
  0x38,
  0x20,
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('yunx/download_storage');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return {
            'uri': 'content://media/external/images/1',
            'fileName': call.arguments['fileName'],
          };
        });
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  test('下载 WebP 赞赏码并按识别出的 MIME 保存到相册', () async {
    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = _Adapter(_webp);
    final result = await GallerySaver(dio: dio).saveImageFromUrl(
      url: 'https://example.com/a.webp',
      developerName: 'CYQawa',
    );

    expect(result.status, GallerySaveStatus.saved);
    expect(result.fileName, endsWith('.webp'));
    expect(calls, hasLength(1));
    expect(calls.single.method, 'saveImage');
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(args['mimeType'], 'image/webp');
    expect(args['fileName'], contains('CYQawa_赞赏码_'));
    expect(args['bytes'], isA<Uint8List>());
    expect((args['bytes'] as Uint8List), _webp);
  });

  test('Android 9- 权限不足时请求权限后重试一次', () async {
    var attempts = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          attempts++;
          if (attempts == 1) {
            throw PlatformException(
              code: 'permission_required',
              message: '需要存储权限',
            );
          }
          return {
            'uri': 'content://media/external/images/2',
            'fileName': call.arguments['fileName'],
          };
        });

    final result = await const GallerySaver(permissions: _FakePermissions())
        .saveImageBytes(bytes: _webp, developerName: 'CYQawa');

    expect(result.status, GallerySaveStatus.saved);
    expect(attempts, 2);
  });

  test('下载失败返回可读错误', () async {
    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = _Adapter(Uint8List(0));
    final result = await GallerySaver(dio: dio).saveImageFromUrl(
      url: 'https://example.com/empty.webp',
      developerName: 'CYQawa',
    );
    expect(result.status, GallerySaveStatus.failed);
    expect(result.message, contains('图片内容为空'));
  });
}
