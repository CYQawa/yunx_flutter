/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_shapes.dart';
import 'app_typography.dart';
import 'color_schemes.dart';

/// 对比度档位，对应 Android 版的 default / medium / high 三套方案。
enum AppContrast { standard, medium, high }

/// 系统栏样式：内容延伸到状态栏下方，图标颜色跟随应用明暗主题。
///
/// 之前完全依赖 Android 主题的默认值，部分设备会把状态栏画成黑色；这里显式
/// 声明透明状态栏并同时给出图标明暗，避免浅色界面顶出一条黑边。
SystemUiOverlayStyle systemBarStyleFor(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: dark
        ? Brightness.light
        : Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );
}

/// 默认蓝色方案。
ColorScheme yunxScheme({
  required Brightness brightness,
  AppContrast contrast = AppContrast.standard,
}) {
  if (brightness == Brightness.dark) {
    return switch (contrast) {
      AppContrast.standard => darkScheme,
      AppContrast.medium => darkMediumContrastScheme,
      AppContrast.high => darkHighContrastScheme,
    };
  }
  return switch (contrast) {
    AppContrast.standard => lightScheme,
    AppContrast.medium => lightMediumContrastScheme,
    AppContrast.high => lightHighContrastScheme,
  };
}

/// 自定义种子色方案（对应原版的颜色卡自选）。
ColorScheme seedScheme(Color seed, {required Brightness brightness}) {
  return ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
}

ThemeData buildTheme({
  required Brightness brightness,
  AppContrast contrast = AppContrast.standard,
  Color? seed,
}) {
  final scheme = seed == null
      ? yunxScheme(brightness: brightness, contrast: contrast)
      : seedScheme(seed, brightness: brightness);

  const shapes = AppShapes.standard;

  return ThemeData(
    colorScheme: scheme,
    textTheme: buildTextTheme(scheme),
    visualDensity: VisualDensity.adaptivePlatformDensity,
    extensions: const [shapes],
    cardTheme: CardThemeData(
      shape: RoundedRectangleBorder(borderRadius: shapes.medium),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: systemBarStyleFor(brightness),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: shapes.extraLarge),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
  );
}
