/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/app/theme/app_theme.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/history/parse_history_repository.dart';
import 'package:yunx/data/network/share_platform.dart';
import 'package:yunx/data/network/video/video_link_parser.dart';
import 'package:yunx/data/network/video/video_models.dart';
import 'package:yunx/data/network/video/video_platform.dart';
import 'package:yunx/features/history/parse_history_page.dart';

VideoParseResult _video() {
  return const VideoParseResult(
    platform: VideoPlatform.bilibili,
    title: '视频作品',
    author: '测试作者',
    authorId: '12345',
    url: 'https://www.bilibili.com/video/BV1xx411c7mD',
    medias: [
      VideoMedia(
        url: 'https://cdn.example.com/v.mp4',
        kind: VideoMediaKind.video,
      ),
    ],
  );
}

void main() {
  testWidgets('解析历史页展示统计、可筛选、再次解析并删除记录', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repository = ParseHistoryRepository(db);
    final detected = VideoLinkParser.parse(
      'https://www.bilibili.com/video/BV1xx411c7mD',
    )!;
    await repository.recordVideo(result: _video(), detected: detected);
    await repository.recordShare(
      platform: SharePlatform.quark,
      shareId: 'share-1',
      title: '网盘分享',
      link: 'https://pan.quark.cn/s/abc',
      pwd: 'a1B2',
      fileCount: 4,
    );

    ParseHistoryEntry? opened;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: ParseHistoryPage(
          repository: repository,
          onOpenEntry: (entry) => opened = entry,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('共 2 条解析记录'), findsOneWidget);
    expect(find.text('视频作品'), findsOneWidget);
    expect(find.text('网盘分享'), findsOneWidget);
    expect(find.textContaining('测试作者'), findsOneWidget);
    expect(find.textContaining('4 项文件'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, '视频'));
    await tester.pumpAndSettle();
    expect(find.text('视频作品'), findsOneWidget);
    expect(find.text('网盘分享'), findsNothing);

    await tester.tap(find.text('视频作品'));
    expect(opened?.title, '视频作品');

    await tester.tap(find.byTooltip('更多操作').first);
    await tester.pumpAndSettle();
    expect(find.text('再次解析'), findsOneWidget);
    expect(find.text('复制链接'), findsOneWidget);
    await tester.tap(find.text('删除记录'));
    await tester.pumpAndSettle();

    expect(await repository.all(), hasLength(1));
    expect(find.text('视频作品'), findsNothing);
    expect(find.text('该分类下还没有记录'), findsOneWidget);

    await tester.tap(find.byTooltip('清空解析历史'));
    await tester.pumpAndSettle();
    expect(find.text('清空解析历史？'), findsOneWidget);
    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();

    expect(await repository.all(), isEmpty);
    expect(find.text('还没有解析记录'), findsOneWidget);
  });

  testWidgets('解析历史页可按标题、作者和链接搜索并清除', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repository = ParseHistoryRepository(db);
    await repository.recordVideo(
      result: _video(),
      detected: VideoLinkParser.parse(
        'https://www.bilibili.com/video/BV1xx411c7mD',
      )!,
    );
    await repository.recordShare(
      platform: SharePlatform.quark,
      shareId: 'share-1',
      title: '网盘分享',
      link: 'https://pan.quark.cn/s/abc',
      pwd: 'a1B2',
      fileCount: 4,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: ParseHistoryPage(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('搜索解析历史'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), '测试作者');
    await tester.pump();
    expect(find.text('视频作品'), findsOneWidget);
    expect(find.text('网盘分享'), findsNothing);
    expect(find.text('找到 1 条记录'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'pan.quark.cn');
    await tester.pump();
    expect(find.text('视频作品'), findsNothing);
    expect(find.text('网盘分享'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '不存在的关键词');
    await tester.pump();
    expect(find.text('没有匹配的记录'), findsOneWidget);

    await tester.tap(find.text('清除搜索'));
    await tester.pump();
    expect(find.text('视频作品'), findsOneWidget);
    expect(find.text('网盘分享'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('搜索栏展开和收起有尺寸与淡入过渡', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repository = ParseHistoryRepository(db);
    await repository.recordShare(
      platform: SharePlatform.quark,
      shareId: 'share-1',
      title: '网盘分享',
      link: 'https://pan.quark.cn/s/abc',
      pwd: 'a1B2',
      fileCount: 4,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: ParseHistoryPage(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('搜索解析历史'));
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(ClipRect), findsWidgets);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('关闭搜索'));
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 110));
    expect(find.byType(TextField), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('空历史页提供去解析入口', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: ParseHistoryPage(
          repository: ParseHistoryRepository(db),
          onClose: () => closed = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('还没有解析记录'), findsOneWidget);
    await tester.tap(find.text('去解析'));
    expect(closed, isTrue);
  });

  testWidgets('解析历史页窄屏布局不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repository = ParseHistoryRepository(db);
    await repository.recordVideo(
      result: _video().copyWith(title: '一个比较长的视频标题，用来验证窄屏下的换行与省略'),
      detected: VideoLinkParser.parse(
        'https://www.bilibili.com/video/BV1xx411c7mD',
      )!,
    );
    await repository.recordShare(
      platform: SharePlatform.quark,
      shareId: 'share-1',
      title: '一个比较长的网盘分享标题，用来验证窄屏下的布局',
      link: 'https://pan.quark.cn/s/abc',
      pwd: 'a1B2',
      fileCount: 14,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: ParseHistoryPage(repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('一个比较长的视频标题'), findsOneWidget);

    await tester.tap(find.byTooltip('搜索解析历史'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '标题');
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
