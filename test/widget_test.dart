/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/app/app.dart';
import 'package:yunx/core/constants.dart';

void main() {
  testWidgets('首页能渲染应用名与版本号', (tester) async {
    await tester.pumpWidget(const YunXApp());
    await tester.pumpAndSettle();

    expect(find.text(AppInfo.displayName), findsWidgets);
    expect(
      find.text('${AppInfo.version} (${AppInfo.buildNumber})'),
      findsOneWidget,
    );
  });

  testWidgets('迁移阶段清单全部渲染，P0 标记为已完成', (tester) async {
    // ListView 只构建可见项，先放大视口
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const YunXApp());
    await tester.pumpAndSettle();

    for (final stage in MigrationStage.values) {
      expect(
        find.text(stage.summary),
        findsOneWidget,
        reason: '阶段 ${stage.id} 的说明未渲染',
      );
    }
    expect(find.text('已完成'), findsOneWidget);
  });

  test('版本号与 pubspec 对齐（1.3.1 / 15）', () {
    expect(AppInfo.version, '1.3.1');
    expect(AppInfo.buildNumber, 15);
  });
}
