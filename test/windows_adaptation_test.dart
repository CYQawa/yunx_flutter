/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/data/system/permissions_client.dart';
import 'package:yunx/features/onboarding/onboarding_page.dart';
import 'package:yunx/features/settings/settings_page.dart';
import 'package:yunx/features/settings/theme_page.dart';

class _DesktopPermissions extends PermissionsClient {
  const _DesktopPermissions();

  @override
  Future<PermissionSnapshot> status() async =>
      const PermissionSnapshot.fallback();
}

Widget _scope(AppSettings settings, Widget child) {
  return AppSettingsScope(
    settings: settings,
    child: MaterialApp(home: child),
  );
}

void _useWindows() {
  debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Windows 欢迎页使用双栏布局和桌面准备页', (tester) async {
    _useWindows();
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    var finished = 0;

    await tester.pumpWidget(
      _scope(
        settings,
        OnboardingPage(
          permissions: const _DesktopPermissions(),
          onFinish: () async => finished++,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('设置向导'), findsOneWidget);
    expect(find.text('欢迎使用 云析'), findsOneWidget);
    expect(find.text('第 1 步，共 3 步'), findsOneWidget);

    await tester.tap(find.text('下一步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('使用前请阅读'), findsOneWidget);

    await tester.tap(find.text('下一步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Windows 准备'), findsOneWidget);
    expect(find.text('下载位置'), findsWidgets);
    expect(find.text('通知权限'), findsNothing);
    expect(find.text('存储权限'), findsNothing);

    final finish = find.widgetWithText(FilledButton, '开始使用');
    expect(tester.widget<FilledButton>(finish).onPressed, isNotNull);
    await tester.tap(finish);
    await tester.pump();
    expect(finished, 1);
  });

  testWidgets('Windows 设置隐藏 Android 项并展示桌面设置', (tester) async {
    _useWindows();
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    final repository = AccountRepository(db);

    await tester.pumpWidget(
      _scope(settings, SettingsPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Windows'), findsOneWidget);
    expect(find.text('打开下载文件夹'), findsOneWidget);
    expect(find.text('完成后打开文件夹'), findsOneWidget);
    expect(find.text('链接打开'), findsNothing);
    expect(find.text('检查更新'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('认证备份'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('认证备份'), findsOneWidget);
  });

  testWidgets('Windows 主题页隐藏 Android 桌面图标设置', (tester) async {
    _useWindows();
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();

    await tester.pumpWidget(_scope(settings, const ThemePage()));
    await tester.pumpAndSettle();

    expect(find.text('主题色'), findsOneWidget);
    expect(find.text('桌面图标'), findsNothing);
  });

  test('完成后打开文件夹设置会落库', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    expect(settings.openFolderAfterDownload, isFalse);

    await settings.setOpenFolderAfterDownload(true);
    expect(settings.openFolderAfterDownload, isTrue);

    final reloaded = AppSettings(db);
    await reloaded.load();
    expect(reloaded.openFolderAfterDownload, isTrue);
  });
}
