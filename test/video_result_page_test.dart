/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/app/theme/app_theme.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/auth/bookmark_repository.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/download/download_models.dart';
import 'package:yunx/data/history/parse_history_repository.dart';
import 'package:yunx/data/network/video/video_link_parser.dart';
import 'package:yunx/data/network/video/video_models.dart';
import 'package:yunx/data/network/video/video_parse_repository.dart';
import 'package:yunx/data/network/video/video_parser.dart';
import 'package:yunx/data/network/video/video_parsers.dart';
import 'package:yunx/data/network/video/video_platform.dart';
import 'package:yunx/data/network/video/video_webview.dart';
import 'package:yunx/features/player/media_playback_source.dart';
import 'package:yunx/features/resolve/resolve_page.dart';
import 'package:yunx/features/resolve/video_result_page.dart';

class _FakeParser extends VideoParser {
  _FakeParser({this.error, this.platform = VideoPlatform.bilibili});

  final VideoParseException? error;
  @override
  final VideoPlatform platform;
  int calls = 0;

  @override
  Future<VideoParseResult> parse(
    DetectedVideoLink link,
    String cookie, {
    VideoWebViewRunner? webView,
  }) async {
    calls++;
    if (error != null) throw error!;
    return VideoParseResult(
      platform: platform,
      title: '作品/标题',
      author: '测试作者',
      authorId: '12345',
      cover: '',
      text: '这是一段完整作品文案，用于验证结果页摘录与下载入口。',
      timestampSeconds: 1700000000,
      url: link.url,
      medias: const [
        VideoMedia(
          url: 'https://cdn.example.com/video.mp4',
          kind: VideoMediaKind.video,
          fileName: '视频.mp4',
        ),
        VideoMedia(
          url: '',
          kind: VideoMediaKind.image,
          fileName: '图片.jpg',
          quality: '原图',
        ),
      ],
    );
  }
}

void main() {
  testWidgets('视频结果页展示标题、文案、视频与图片，并可批量下载', (tester) async {
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    final parser = _FakeParser();
    final repository = VideoParseRepository(
      accounts: accounts,
      parsers: VideoParsers(parsers: [parser]),
    );
    final link = VideoLinkParser.parse(
      'https://www.bilibili.com/video/BV1xx411c7mD',
    )!;
    final downloaded = <List<DownloadRequest>>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: VideoResultPage(
          link: link,
          repository: repository,
          onDownload: (requests) async => downloaded.add(requests),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('作品/标题'), findsWidgets);
    expect(find.text('测试作者  @12345'), findsOneWidget);
    expect(find.text('测试作者'), findsOneWidget);
    expect(find.text('@12345'), findsOneWidget);
    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.text('视频'), findsWidgets);
    expect(find.text('图片'), findsWidgets);
    expect(find.text('下载全部 2 项'), findsOneWidget);
    expect(find.text('视频.mp4'), findsOneWidget);
    expect(find.text('图片.jpg'), findsOneWidget);
    expect(find.textContaining('完整作品文案'), findsWidgets);

    await tester.tap(find.text('下载全部 2 项'));
    await tester.pumpAndSettle();

    expect(downloaded.length, 1);
    expect(downloaded.single.length, 2);
    expect(downloaded.single.first.fileName, '作品_标题/视频.mp4');
    expect(downloaded.single.last.fileName, '作品_标题/图片.jpg');
    await database.close();
  });

  testWidgets('解析成功后写入解析历史', (tester) async {
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    final history = ParseHistoryRepository(database);
    final parser = _FakeParser();
    final repository = VideoParseRepository(
      accounts: accounts,
      parsers: VideoParsers(parsers: [parser]),
    );
    final link = VideoLinkParser.parse(
      'https://www.bilibili.com/video/BV1xx411c7mD',
    )!;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: VideoResultPage(
          link: link,
          repository: repository,
          history: history,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final entries = await history.all();
    expect(entries, hasLength(1));
    expect(entries.single.title, '作品/标题');
    expect(entries.single.platformName, '哔哩哔哩');
    expect(entries.single.author, '测试作者 @12345');
    expect(entries.single.detail, '1 个视频 · 1 张图片');
    expect(entries.single.link, link.url);
    await database.close();
  });

  testWidgets('作者信息可点击复制，右上角可添加收藏', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    final bookmarks = BookmarkRepository(database);
    final parser = _FakeParser();
    final repository = VideoParseRepository(
      accounts: accounts,
      parsers: VideoParsers(parsers: [parser]),
    );
    final link = VideoLinkParser.parse(
      'https://www.bilibili.com/video/BV1xx411c7mD',
    )!;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: VideoResultPage(
          link: link,
          repository: repository,
          bookmarks: bookmarks,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('测试作者  @12345'));
    await tester.pumpAndSettle();
    expect(copied, contains('测试作者'));
    expect(find.text('作者信息已复制'), findsOneWidget);

    await tester.tap(find.byTooltip('添加收藏'));
    await tester.pumpAndSettle();
    expect(find.text('收藏视频'), findsOneWidget);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final saved = await bookmarks.all();
    expect(saved, hasLength(1));
    expect(saved.single.title, '作品/标题');
    expect(saved.single.link, link.url);
    expect(saved.single.platform, '哔哩哔哩');
    expect(saved.single.category, '视频');
    await database.close();
  });

  testWidgets('解析失败展示错误分类与登录入口，并可重试', (tester) async {
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    final parser = _FakeParser(
      platform: VideoPlatform.xhs,
      error: const VideoParseException(
        VideoParseErrorKind.unsupported,
        '小红书要求登录后才能查看笔记内容，请先到「账号」页登录小红书',
      ),
    );
    final repository = VideoParseRepository(
      accounts: accounts,
      parsers: VideoParsers(parsers: [parser]),
    );
    final link = VideoLinkParser.parse(
      'https://www.xiaohongshu.com/explore/65a1b2c3d4e5f67890123456',
    )!;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: VideoResultPage(link: link, repository: repository),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('解析失败'), findsWidgets);
    expect(find.textContaining('小红书要求登录'), findsOneWidget);
    expect(find.text('小红书 需要登录'), findsOneWidget);
    expect(find.text('去登录'), findsWidgets);
    expect(find.text('重新解析'), findsOneWidget);

    await tester.tap(find.text('重新解析'));
    await tester.pumpAndSettle();

    expect(parser.calls, 2);
    expect(find.text('解析失败'), findsWidgets);
    await database.close();
  });

  testWidgets('解析页剪贴板建议能识别视频链接', (tester) async {
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    final bookmarks = BookmarkRepository(database);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return const {'text': 'https://www.bilibili.com/video/BV1xx411c7mD'};
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: Scaffold(
          body: ResolvePage(repository: accounts, bookmarks: bookmarks),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('检测到 哔哩哔哩 视频链接'), findsOneWidget);
    expect(find.text('粘贴并解析'), findsOneWidget);
    await database.close();
  });

  testWidgets('解析页优先识别视频链接并跳转结果页', (tester) async {
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    final bookmarks = BookmarkRepository(database);
    final parser = _FakeParser();
    final repository = VideoParseRepository(
      accounts: accounts,
      parsers: VideoParsers(parsers: [parser]),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: Scaffold(
          body: ResolvePage(
            repository: accounts,
            bookmarks: bookmarks,
            videoRepository: repository,
          ),
        ),
      ),
    );
    await tester.pump();

    final linkField = find.byType(TextField).first;
    await tester.enterText(
      linkField,
      'https://www.bilibili.com/video/BV1xx411c7mD',
    );
    await tester.pump();
    expect(find.textContaining('识别到 哔哩哔哩 视频'), findsOneWidget);
    expect(find.text('视频链接无需提取码，解析后会直接展示可下载的视频或图片'), findsOneWidget);

    await tester.tap(find.text('开始解析'));
    await tester.pumpAndSettle();

    expect(parser.calls, 1);
    expect(find.text('作品/标题'), findsWidgets);
    expect(find.text('下载全部 2 项'), findsOneWidget);
    await database.close();
  });

  testWidgets('解析历史中的视频记录可再次解析', (tester) async {
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    final bookmarks = BookmarkRepository(database);
    final history = ParseHistoryRepository(database);
    final parser = _FakeParser();
    final repository = VideoParseRepository(
      accounts: accounts,
      parsers: VideoParsers(parsers: [parser]),
    );
    final detected = VideoLinkParser.parse(
      'https://www.bilibili.com/video/BV1xx411c7mD',
    )!;
    await history.recordVideo(
      result: VideoParseResult(
        platform: VideoPlatform.bilibili,
        title: '历史作品',
        url: detected.url,
      ),
      detected: detected,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: Scaffold(
          body: ResolvePage(
            repository: accounts,
            bookmarks: bookmarks,
            videoRepository: repository,
            history: history,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('解析历史'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('历史作品'));
    await tester.pumpAndSettle();

    expect(parser.calls, 1);
    expect(find.text('作品/标题'), findsWidgets);
    expect(find.text('下载全部 2 项'), findsOneWidget);
    await database.close();
  });
  testWidgets('首条视频先显示播放位，点击后才创建在线播放器', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    final parser = _FakeParser();
    final repository = VideoParseRepository(
      accounts: accounts,
      parsers: VideoParsers(parsers: [parser]),
    );
    final link = VideoLinkParser.parse(
      'https://www.bilibili.com/video/BV1xx411c7mD',
    )!;
    final sources = <MediaPlaybackSource>[];
    bool? capturedAutoPlay;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: VideoResultPage(
          link: link,
          repository: repository,
          playerBuilder: (source, {bool autoPlay = true}) {
            sources.add(source);
            capturedAutoPlay = autoPlay;
            return const ColoredBox(
              key: ValueKey('fake-result-player'),
              color: Colors.black,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('点击在线播放'), findsOneWidget);
    expect(sources, isEmpty);
    expect(find.byKey(const ValueKey('fake-result-player')), findsNothing);

    await tester.tap(find.text('点击在线播放'));
    await tester.pump();

    expect(sources, hasLength(1));
    expect(sources.single.url, 'https://cdn.example.com/video.mp4');
    expect(capturedAutoPlay, isTrue);
    expect(find.byKey(const ValueKey('fake-result-player')), findsOneWidget);
    await database.close();
  });
}
