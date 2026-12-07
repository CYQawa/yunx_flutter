/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/developer/developer_api.dart';
import 'package:yunx/data/developer/developer_models.dart';
import 'package:yunx/data/system/gallery_saver.dart';
import 'package:yunx/features/support/developer_controller.dart';
import 'package:yunx/features/support/developer_detail_page.dart';
import 'package:yunx/features/support/support_developers_page.dart';

class _Adapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final payload = {
      'success': true,
      'code': 0,
      'message': 'ok',
      'data': {
        'total': 2,
        'list': [
          {
            'id': 'dev_a',
            'name': 'CYQawa',
            'bio': '客户端与后端开发',
            'avatarUrl': null,
            'qrImage': 'https://example.com/a.webp',
            'sortOrder': 0,
          },
          {
            'id': 'dev_b',
            'name': '雑魚',
            'bio': 'Windows 端开发',
            'avatarUrl': 'https://example.com/b.png',
            'qrImage': 'https://example.com/b.webp',
            'sortOrder': 10,
          },
        ],
      },
    };
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

DeveloperController _controller() {
  final dio = Dio(
    BaseOptions(
      baseUrl: DeveloperApi.baseUrl,
      validateStatus: (_) => true,
      responseType: ResponseType.plain,
    ),
  )..httpClientAdapter = _Adapter();
  return DeveloperController(api: DeveloperApi(dio: dio));
}

class _FailingApi extends DeveloperApi {
  @override
  Future<List<Developer>> fetchDevelopers({bool force = false}) async {
    throw const DeveloperApiException('网络不可用');
  }
}

class _FakeSaver extends GallerySaver {
  const _FakeSaver(this.result);

  final GallerySaveResult result;

  @override
  Future<GallerySaveResult> saveImageFromUrl({
    required String url,
    required String developerName,
  }) async => result;
}

Developer _developer() => const Developer(
  id: 'dev_a',
  name: 'CYQawa',
  bio: '客户端与后端开发',
  avatarUrl: null,
  qrImage: 'https://example.com/a.webp',
  sortOrder: 0,
);

void main() {
  setUp(DeveloperApi.clearCache);
  tearDown(DeveloperApi.clearCache);

  testWidgets('支持开发者列表展示开发者，点击进入详情与赞赏码', (tester) async {
    final controller = _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: SupportDevelopersPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('支持开发者'), findsOneWidget);
    expect(find.text('CYQawa'), findsOneWidget);
    expect(find.text('雑魚'), findsOneWidget);
    expect(find.text('客户端与后端开发'), findsOneWidget);
    expect(find.textContaining('网络不可用'), findsNothing);

    await tester.tap(find.text('CYQawa'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));

    expect(find.text('开发者详情'), findsOneWidget);
    expect(find.text('赞赏码'), findsOneWidget);
    expect(find.byKey(const ValueKey('developer-qr')), findsOneWidget);
  });

  testWidgets('接口失败时展示内置开发者列表并提示', (tester) async {
    final controller = DeveloperController(api: _FailingApi());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: SupportDevelopersPage(controller: controller)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.text('网络不可用，当前展示内置开发者列表'), findsOneWidget);
    expect(find.text('CYQawa'), findsOneWidget);
    expect(find.text('雑魚'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
  });

  testWidgets('Android 详情页可保存赞赏码到相册', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DeveloperDetailPage(
          developer: _developer(),
          gallerySaver: const _FakeSaver(
            GallerySaveResult.saved('CYQawa_赞赏码.webp'),
          ),
          gallerySupported: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('保存到相册'), findsOneWidget);
    await tester.ensureVisible(find.text('保存到相册'));
    await tester.pump();
    await tester.tap(find.text('保存到相册'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('已保存到相册'), findsOneWidget);
  });

  testWidgets('点击赞赏码进入全屏查看并可关闭', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DeveloperDetailPage(
          developer: _developer(),
          gallerySupported: false,
        ),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.byKey(const ValueKey('developer-qr')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('developer-qr')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));
    expect(find.text('CYQawa · 双指缩放'), findsOneWidget);

    await tester.tap(find.byTooltip('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));
    expect(find.text('开发者详情'), findsOneWidget);
  });
}
