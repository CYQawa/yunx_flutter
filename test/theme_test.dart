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
}
