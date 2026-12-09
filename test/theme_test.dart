/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/app/theme/app_shapes.dart';
import 'package:yunx/app/theme/app_theme.dart';
import 'package:yunx/app/theme/app_typography.dart';
import 'package:yunx/app/theme/color_schemes.dart';

void main() {
  test('默认方案与原版调色板一致', () {
    expect(lightScheme.primary, const Color(0xFF415F91));
    expect(lightScheme.surface, const Color(0xFFF9F9FF));
    expect(darkScheme.primary, const Color(0xFFAAC7FF));
    expect(darkScheme.surface, const Color(0xFF111318));
  });

  test('按亮度和对比度取到对应方案', () {
    expect(yunxScheme(brightness: Brightness.light), lightScheme);
    expect(
      yunxScheme(brightness: Brightness.light, contrast: AppContrast.high),
      lightHighContrastScheme,
    );
    expect(
      yunxScheme(brightness: Brightness.dark, contrast: AppContrast.medium),
      darkMediumContrastScheme,
    );
  });

  test('自定义种子色与默认方案不同', () {
    final seeded = seedScheme(
      const Color(0xFF00A000),
      brightness: Brightness.light,
    );
    expect(seeded.primary, isNot(lightScheme.primary));
  });

  test('排版按原版刻度覆盖', () {
    final text = buildTextTheme(lightScheme);
    expect(text.headlineMedium?.fontSize, 28);
    expect(text.headlineMedium?.height, closeTo(36 / 28, 0.001));
    expect(text.titleLarge?.fontWeight, FontWeight.w600);
    expect(text.bodyMedium?.fontSize, 14);
    expect(text.bodyMedium?.letterSpacing, 0.25);
    expect(text.labelSmall?.fontSize, 11);
  });

  test('圆角刻度与列表组圆角', () {
    const shapes = AppShapes.standard;
    expect(shapes.large, const BorderRadius.all(Radius.circular(16)));
    expect(shapes.extraExtraLarge, const BorderRadius.all(Radius.circular(48)));

    const outer = Radius.circular(16);
    const inner = Radius.circular(2);
    expect(shapes.listGroup(0, 1), const BorderRadius.all(outer));
    expect(
      shapes.listGroup(0, 3),
      const BorderRadius.only(
        topLeft: outer,
        topRight: outer,
        bottomLeft: inner,
        bottomRight: inner,
      ),
    );
    expect(shapes.listGroup(1, 3), const BorderRadius.all(inner));
    expect(
      shapes.listGroup(2, 3),
      const BorderRadius.only(
        topLeft: inner,
        topRight: inner,
        bottomLeft: outer,
        bottomRight: outer,
      ),
    );
  });

  test('主题里挂上了排版与圆角扩展', () {
    final theme = buildTheme(brightness: Brightness.light);
    expect(theme.textTheme.headlineMedium?.fontSize, 28);
    expect(theme.extension<AppShapes>(), AppShapes.standard);
  });

  test('系统栏透明且图标明暗跟随主题', () {
    final light = systemBarStyleFor(Brightness.light);
    expect(light.statusBarColor, Colors.transparent);
    expect(light.statusBarIconBrightness, Brightness.dark);
    expect(light.systemNavigationBarColor, Colors.transparent);
    expect(light.systemNavigationBarContrastEnforced, isFalse);

    final dark = systemBarStyleFor(Brightness.dark);
    expect(dark.statusBarIconBrightness, Brightness.light);
    expect(dark.systemNavigationBarIconBrightness, Brightness.light);
  });
}
