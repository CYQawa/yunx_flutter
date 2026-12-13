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
import 'package:yunx/app/app.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/settings/app_settings.dart';

/// 取某个文案所在页面层的透明度，用来判断该页当前是否可见。
double _layerOpacity(WidgetTester tester, String text) {
  final finder = find.ancestor(
    of: find.text(text),
    matching: find.byType(AnimatedOpacity),
  );
  return tester.widget<AnimatedOpacity>(finder.first).opacity;
}

final _db = AppDatabase.memory();
final _repository = AccountRepository(_db);

Future<Widget> _app() async {
  final settings = AppSettings(_repository.database);
  await settings.load();
  await settings.setOnboardingShown(true);
  return YunXApp(repository: _repository, settings: settings);
}

void main() {
  testWidgets('启动停在解析页', (tester) async {
    await tester.pumpWidget(await _app());
    await tester.pumpAndSettle();

    expect(_layerOpacity(tester, '开始解析'), 1);
    expect(_layerOpacity(tester, '暂无下载任务'), 0);
  });

  testWidgets('点下载切到下载页', (tester) async {
    // 默认测试视口是 800×600，会走侧边栏；这里用手机尺寸
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(await _app());
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.download_outlined),
      ),
    );
    // 下载页有循环波浪动画，等到切换动画结束即可
    await tester.pump(const Duration(milliseconds: 600));

    expect(_layerOpacity(tester, '暂无下载任务'), 1);
    expect(_layerOpacity(tester, '开始解析'), 0);
  });

  testWidgets('切页有过渡动画而不是瞬间跳变', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(await _app());
    await tester.pumpAndSettle();

    double dx() => tester.getTopLeft(find.text('暂无下载任务')).dx;
    final before = dx();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.download_outlined),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final mid = dx();

    await tester.pump(const Duration(milliseconds: 600));
    final after = dx();

    // 从右侧滑入：起始在右，结束在左，中间帧必须停在两者之间
    expect(before, greaterThan(after));
    expect(mid, lessThan(before));
    expect(mid, greaterThan(after));
  });

  testWidgets('窄屏用底部导航', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(await _app());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('宽屏用侧边导航', (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(await _app());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('Windows 宽屏使用扩展侧栏和品牌区', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(await _app());
    await tester.pumpAndSettle();

    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.extended, isTrue);
    expect(find.text('云析'), findsOneWidget);
    expect(find.text('v1.0.0-beta'), findsOneWidget);
  });

  testWidgets('矮横屏也用侧边导航', (tester) async {
    tester.view.physicalSize = const Size(700, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(await _app());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
  });
}
