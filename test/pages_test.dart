/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/app/app.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/auth/bookmark_repository.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/app/navigation/app_shell.dart';
import 'package:yunx/core/constants.dart';
import 'package:yunx/data/download/download_models.dart';
import 'package:yunx/data/download/download_repository.dart';
import 'package:yunx/features/download/download_controller.dart';
import 'package:yunx/features/download/download_page.dart';
import 'package:yunx/features/drive/drive_page.dart';
import 'package:yunx/features/resolve/resolve_page.dart';
import 'package:yunx/features/settings/settings_page.dart';

/// 把单个页面放进最小可用的 MaterialApp 里渲染。
Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

final _db = AppDatabase.memory();
final _repository = AccountRepository(_db);
final _bookmarks = BookmarkRepository(_db);
AccountRepository _repo() => _repository;

Future<Widget> _app() async {
  final settings = AppSettings(_repository.database);
  await settings.load();
  await settings.setOnboardingShown(true);
  return YunXApp(repository: _repository, settings: settings);
}

void main() {
  testWidgets('解析页版式', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrap(ResolvePage(repository: _repo(), bookmarks: _bookmarks)),
    );
    await tester.pumpAndSettle();

    expect(find.text('粘贴分享链接或口令，一键解析网盘与视频内容'), findsOneWidget);
    expect(find.text('开始解析'), findsOneWidget);
    expect(find.text('提取码（可选）'), findsOneWidget);
    expect(find.text('快捷方式'), findsOneWidget);
    expect(find.text('还没有快捷方式'), findsOneWidget);
    expect(find.byTooltip('解析历史'), findsOneWidget);
  });

  testWidgets('粘贴链接后显示识别结果', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrap(ResolvePage(repository: _repo(), bookmarks: _bookmarks)),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      'https://pan.quark.cn/s/Abc123?pwd=a1B2',
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('识别到 夸克网盘'), findsOneWidget);
    expect(find.textContaining('提取码 a1B2'), findsOneWidget);
  });

  testWidgets('解析页解析历史入口可打开历史页', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrap(ResolvePage(repository: _repo(), bookmarks: _bookmarks)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('解析历史'));
    await tester.pumpAndSettle();

    expect(find.text('解析历史'), findsOneWidget);
    expect(find.text('还没有解析记录'), findsOneWidget);
  });

  testWidgets('账号页两个分组都在', (tester) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(DrivePage(repository: _repo())));
    await tester.pumpAndSettle();

    expect(find.text('网盘账号'), findsOneWidget);
    expect(find.text('视频解析'), findsOneWidget);
    expect(find.text('夸克网盘'), findsOneWidget);
    expect(find.text('115 网盘'), findsOneWidget);
    expect(find.text('哔哩哔哩'), findsOneWidget);
    expect(find.text('未登录'), findsWidgets);
  });

  testWidgets('下载页展示真实任务状态', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final db = AppDatabase.memory();
    final repository = DownloadRepository(db);
    final controller = DownloadController(repository: repository);
    addTearDown(() {
      controller.dispose();
      db.close();
    });
    await controller.start();
    final running = await repository.insert(
      const DownloadRequest(
        url: 'https://e.test/a.zip',
        fileName: '测试任务-a.zip',
      ),
      workDir: '/tmp/yunx-test-a',
    );
    await repository.updatePlan(
      running,
      finalUrl: 'https://e.test/a.zip',
      totalSize: 1024,
      chunkCount: 1,
      mimeType: 'application/zip',
      etag: '',
      lastModified: '',
    );
    await repository.updateStatus(running, DownloadStatus.downloading);
    final paused = await repository.insert(
      const DownloadRequest(
        url: 'https://e.test/b.zip',
        fileName: '测试任务-b.zip',
      ),
      workDir: '/tmp/yunx-test-b',
    );
    await repository.updateStatus(paused, DownloadStatus.paused);
    await controller.reload();
    await tester.pumpWidget(
      DownloadScope(
        controller: controller,
        child: const MaterialApp(home: Scaffold(body: DownloadPage())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('测试任务-a.zip'), findsOneWidget);
    expect(find.textContaining('下载中 ·'), findsOneWidget);
    expect(find.textContaining('已暂停 ·'), findsOneWidget);
    expect(find.text('全部暂停'), findsOneWidget);
    expect(find.text('删除全部'), findsOneWidget);
  });

  testWidgets('下载页文件夹总进度计入排队任务', (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final db = AppDatabase.memory();
    final repository = DownloadRepository(db);
    final controller = DownloadController(repository: repository);
    addTearDown(() {
      controller.dispose();
      db.close();
    });
    await controller.start();
    final first = await repository.insert(
      const DownloadRequest(
        url: 'https://e.test/a.bin',
        fileName: '测试文件夹/一/a.bin',
        totalSize: 100,
      ),
      workDir: '/tmp/yunx-folder-a',
    );
    await repository.insert(
      const DownloadRequest(
        url: 'https://e.test/b.bin',
        fileName: '测试文件夹/二/b.bin',
        totalSize: 200,
      ),
      workDir: '/tmp/yunx-folder-b',
    );
    await repository.updateProgress(first, 100, 100);
    await repository.updateStatus(first, DownloadStatus.completed);
    await controller.reload();
    await tester.pumpWidget(
      DownloadScope(
        controller: controller,
        child: const MaterialApp(home: Scaffold(body: DownloadPage())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('测试文件夹'), findsOneWidget);
    // 排队中的 200 B 也计入总大小，进度不能按已完成的 100 B 算成 100%。
    expect(find.textContaining('1/2 个文件'), findsOneWidget);
    expect(find.textContaining('100 B / 300 B'), findsOneWidget);
    expect(find.text('33%'), findsOneWidget);
    expect(find.text('一/a.bin'), findsOneWidget);

    await tester.tap(find.text('测试文件夹'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('一/a.bin'), findsNothing);
  });

  testWidgets('下载页空列表时显示空态', (tester) async {
    final db = AppDatabase.memory();
    final controller = DownloadController(repository: DownloadRepository(db));
    await controller.start();
    addTearDown(() {
      controller.dispose();
      db.close();
    });
    await tester.pumpWidget(
      DownloadScope(
        controller: controller,
        child: const MaterialApp(home: Scaffold(body: DownloadPage())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂无下载任务'), findsOneWidget);
  });

  testWidgets('设置页六个分组齐全', (tester) async {
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const SettingsPage()));
    await tester.pumpAndSettle();

    for (final title in ['下载', '外观', '通用', '认证备份', '链接唤起', '关于']) {
      expect(find.text(title), findsOneWidget, reason: '缺少分组 $title');
    }
    expect(find.text('关于云析'), findsOneWidget);
  });

  testWidgets('下载 Tab 才有悬浮按钮', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(await _app());
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.download_outlined),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  test('版本号与 pubspec 对齐（1.0.0-beta / 1）', () {
    expect(AppInfo.version, '1.0.0-beta');
    expect(AppInfo.buildNumber, 1);
  });

  // 保证 AppShell 引用存在（导航测试里已间接覆盖）
  test('外壳类型可用', () {
    expect(AppShell(repository: _repo()), isA<AppShell>());
  });
}
