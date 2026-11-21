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
import 'package:yunx/data/announcement/announcement_api.dart';
import 'package:yunx/data/announcement/announcement_read_store.dart';
import 'package:yunx/data/announcement/announcement_time.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/settings/app_settings.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);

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

ResponseBody _body(Object? payload, {int status = 200}) {
  final text = payload is String ? payload : jsonEncode(payload);
  return ResponseBody.fromString(
    text,
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

AnnouncementApi _api(_Adapter adapter) {
  final dio = Dio(
    BaseOptions(
      baseUrl: 'http://yunx.test',
      validateStatus: (_) => true,
      responseType: ResponseType.plain,
    ),
  )..httpClientAdapter = adapter;
  return AnnouncementApi(dio: dio);
}

void main() {
  test('解析公告列表并带上分页参数', () async {
    final adapter = _Adapter(
      (_) => _body({
        'success': true,
        'data': {
          'total': 1,
          'page': 1,
          'pageSize': 100,
          'totalPages': 1,
          'hasMore': false,
          'list': [
            {
              'id': 'a',
              'title': '欢迎',
              'summary': '摘要',
              'publishAt': '2026-11-20T10:00:00Z',
              'author': '云析',
              'viewCount': 3,
              'publisher': {'name': '团队'},
              'isPinned': true,
              'createdAt': '2026-11-20T09:00:00Z',
            },
          ],
        },
      }),
    );
    final page = await _api(adapter).fetchPage(page: 2, pageSize: 50);

    expect(page.list.single.title, '欢迎');
    expect(page.list.single.displayPublisher, '团队');
    expect(page.list.single.isPinned, isTrue);
    expect(adapter.requests.single.path, '/api/v1/announcements');
    expect(adapter.requests.single.queryParameters['page'], 2);
    expect(adapter.requests.single.queryParameters['pageSize'], 50);
  });

  test('详情接口编码公告 id，并解析正文', () async {
    final adapter = _Adapter(
      (options) => _body({
        'success': true,
        'data': {
          'id': 'a/b',
          'title': '详情',
          'summary': '摘要',
          'content': '正文',
          'images': ['https://img/1.png', 'https://img/1.png'],
        },
      }),
    );
    final detail = await _api(adapter).fetchDetail('a/b');

    expect(detail.content, '正文');
    expect(detail.images, ['https://img/1.png']);
    expect(adapter.requests.single.path, '/api/v1/announcements/a%2Fb');
  });

  test('接口错误按 Kotlin 文案处理', () async {
    expect(
      () => _api(_Adapter((_) => _body(''))).fetchPage(),
      throwsA(
        isA<AnnouncementException>().having(
          (error) => error.message,
          'message',
          '响应为空（HTTP 200）',
        ),
      ),
    );
    expect(
      () => _api(_Adapter((_) => _body('not-json'))).fetchPage(),
      throwsA(
        isA<AnnouncementException>().having(
          (error) => error.message,
          'message',
          '响应格式异常',
        ),
      ),
    );
    expect(
      () =>
          _api(_Adapter((_) => _body({'success': false, 'message': '服务维护中'})))
              .fetchPage(),
      throwsA(
        isA<AnnouncementException>().having(
          (error) => error.message,
          'message',
          '服务维护中',
        ),
      ),
    );
  });

  test('已读记录持久化且重复标记不新增', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final store = AnnouncementReadStore(db);
    final ids = <String>{};

    expect(await store.markRead('a', ids), isTrue);
    expect(await store.markRead('a', ids), isFalse);
    await store.markRead('b', ids);
    expect(await store.markAllRead(['b', 'c'], ids), 1);
    expect(ids, {'a', 'b', 'c'});

    final reloaded = await AnnouncementReadStore(db).load();
    expect(reloaded, {'a', 'b', 'c'});
    expect(reloaded.first, 'c');
  });

  test('欢迎页开关持久化，默认关闭', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    expect(settings.onboardingShown, isFalse);

    await settings.setOnboardingShown(true);
    final reloaded = AppSettings(db);
    await reloaded.load();
    expect(reloaded.onboardingShown, isTrue);

    await reloaded.setOnboardingShown(false);
    final again = AppSettings(db);
    await again.load();
    expect(again.onboardingShown, isFalse);
  });

  test('相对时间与日期格式', () {
    final now = DateTime(2026, 11, 21, 12);
    expect(
      relativeTime(now.subtract(const Duration(seconds: 20)), now: now),
      '刚刚',
    );
    expect(
      relativeTime(now.subtract(const Duration(minutes: 5)), now: now),
      '5 分钟前',
    );
    expect(
      relativeTime(now.subtract(const Duration(hours: 3)), now: now),
      '3 小时前',
    );
    expect(
      relativeTime(now.subtract(const Duration(days: 2)), now: now),
      '2 天前',
    );
    expect(
      formatAnnouncementDateTime(DateTime(2026, 11, 21, 9, 5)),
      '2026-11-21 09:05',
    );
  });
}
