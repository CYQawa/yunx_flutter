/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/app/navigation/app_top_bar.dart';
import 'package:yunx/app/navigation/main_tab.dart';
import 'package:yunx/data/announcement/announcement_api.dart';
import 'package:yunx/data/announcement/announcement_models.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/features/announcements/announcement_controller.dart';
import 'package:yunx/features/announcements/announcement_list_page.dart';
import 'package:yunx/features/announcements/announcement_popup.dart';

Announcement _item(
  String id,
  String title, {
  bool pinned = false,
  bool withDetail = false,
}) {
  return Announcement(
    id: id,
    title: title,
    summary: '$title 的摘要',
    content: withDetail ? '## 正文\n这是公告正文。' : null,
    coverImage: null,
    images: const [],
    publishAt: '2026-11-20T10:00:00Z',
    author: '云析团队',
    viewCount: 12,
    publisher: const AnnouncementPublisher(name: '云析'),
    isPinned: pinned,
    pinnedAt: null,
    pinExpireAt: null,
    sortOrder: 0,
    createdAt: '2026-11-20T10:00:00Z',
    updatedAt: '2026-11-20T10:00:00Z',
  );
}

class _FakeAnnouncementApi extends AnnouncementApi {
  _FakeAnnouncementApi(this.items);

  final List<Announcement> items;
  int pageCalls = 0;
  int detailCalls = 0;

  @override
  Future<AnnouncementPage> fetchPage({
    int page = 1,
    int pageSize = AnnouncementApi.pageSize,
  }) async {
    pageCalls++;
    return AnnouncementPage(
      total: items.length,
      page: 1,
      pageSize: pageSize,
      totalPages: 1,
      hasMore: false,
      list: items,
    );
  }

  @override
  Future<Announcement> fetchDetail(String id) async {
    detailCalls++;
    final item = items.firstWhere((item) => item.id == id);
    return _item(item.id, item.title, pinned: item.isPinned, withDetail: true);
  }
}

void main() {
  late AppDatabase db;
  late _FakeAnnouncementApi api;
  late AnnouncementController controller;

  setUp(() async {
    db = AppDatabase.memory();
    api = _FakeAnnouncementApi([
      _item('a', '置顶公告', pinned: true),
      _item('b', '普通公告'),
    ]);
    controller = AnnouncementController(database: db, api: api);
    await controller.start();
  });

  tearDown(() async {
    controller.dispose();
    await db.close();
  });

  testWidgets('未读公告角标完整落在顶栏内，不再使用会越界的 Badge', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              buildTopBar(tab: MainTab.resolve, unreadAnnouncements: 3),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('3'), findsOneWidget);
    expect(find.byType(Badge), findsNothing);
    final badge = tester.getRect(find.text('3'));
    expect(badge.left, greaterThan(0));
    expect(badge.top, greaterThanOrEqualTo(0));
    expect(badge.right, lessThan(tester.view.physicalSize.width));
  });

  testWidgets('公告列表显示置顶/未读并进入详情后标为已读', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: AnnouncementListPage(controller: controller)),
    );
    await tester.pump();

    expect(find.text('公告'), findsOneWidget);
    expect(find.text('置顶公告'), findsOneWidget);
    expect(find.text('普通公告'), findsOneWidget);
    expect(find.text('置顶'), findsOneWidget);
    expect(find.text('全部标为已读'), findsOneWidget);
    expect(controller.unreadCount, 2);

    await tester.tap(find.text('置顶公告'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    await tester.pump();

    expect(find.text('公告详情'), findsOneWidget);
    expect(find.byTooltip('刷新'), findsNothing);
    expect(find.textContaining('这是公告正文。', findRichText: true), findsOneWidget);
    expect(controller.isRead('a'), isTrue);
    expect(controller.unreadCount, 1);
    expect(api.detailCalls, 1);
  });

  testWidgets('启动弹窗展示置顶公告，知道了返回 false', (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await showAnnouncementPopup(
                    context,
                    _item('a', '置顶公告', pinned: true),
                  );
                },
                child: const Text('显示'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('显示'));
    await tester.pumpAndSettle();

    expect(find.text('置顶公告'), findsNWidgets(2));
    expect(find.text('查看详情'), findsOneWidget);
    expect(find.text('知道了'), findsOneWidget);

    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('全部标为已读会清空未读角标', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: AnnouncementListPage(controller: controller)),
    );
    await tester.pump();

    await tester.tap(find.text('全部标为已读'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(controller.unreadCount, 0);
    expect(find.text('已将 2 条公告标为已读'), findsOneWidget);
  });
}
