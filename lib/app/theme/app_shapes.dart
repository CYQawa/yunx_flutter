/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

/// 圆角刻度，对应 Android 版 ExpressiveShapes。
///
/// Flutter 没有全局 Shapes，用 ThemeExtension 承载，组件按需取用。
@immutable
class AppShapes extends ThemeExtension<AppShapes> {
  const AppShapes({
    this.extraSmall = const BorderRadius.all(Radius.circular(4)),
    this.small = const BorderRadius.all(Radius.circular(8)),
    this.medium = const BorderRadius.all(Radius.circular(12)),
    this.large = const BorderRadius.all(Radius.circular(16)),
    this.largeIncreased = const BorderRadius.all(Radius.circular(20)),
    this.extraLarge = const BorderRadius.all(Radius.circular(28)),
    this.extraLargeIncreased = const BorderRadius.all(Radius.circular(32)),
    this.extraExtraLarge = const BorderRadius.all(Radius.circular(48)),
  });

  final BorderRadius extraSmall;
  final BorderRadius small;
  final BorderRadius medium;
  final BorderRadius large;
  final BorderRadius largeIncreased;
  final BorderRadius extraLarge;
  final BorderRadius extraLargeIncreased;
  final BorderRadius extraExtraLarge;

  static const AppShapes standard = AppShapes();

  /// 列表组内相邻两项之间的衔接内圆角。
  static const double _innerCorner = 2;

  static AppShapes of(BuildContext context) =>
      Theme.of(context).extension<AppShapes>() ?? standard;

  /// 分段圆角：一组首尾相接的列表项看起来像一整块。
  ///
  /// 首项只圆上两角、末项只圆下两角，中间项留很小的内圆角。
  BorderRadius listGroup(int index, int count) {
    const outer = Radius.circular(16);
    const inner = Radius.circular(_innerCorner);

    if (count <= 1) return const BorderRadius.all(outer);

    if (index <= 0) {
      return const BorderRadius.only(topLeft: outer, topRight: outer, bottomLeft: inner, bottomRight: inner);
    }
    if (index >= count - 1) {
      return const BorderRadius.only(topLeft: inner, topRight: inner, bottomLeft: outer, bottomRight: outer);
    }
    return const BorderRadius.all(inner);
  }

  @override
  AppShapes copyWith({
    BorderRadius? extraSmall,
    BorderRadius? small,
    BorderRadius? medium,
    BorderRadius? large,
    BorderRadius? largeIncreased,
    BorderRadius? extraLarge,
    BorderRadius? extraLargeIncreased,
    BorderRadius? extraExtraLarge,
  }) {
    return AppShapes(
      extraSmall: extraSmall ?? this.extraSmall,
      small: small ?? this.small,
      medium: medium ?? this.medium,
      large: large ?? this.large,
      largeIncreased: largeIncreased ?? this.largeIncreased,
      extraLarge: extraLarge ?? this.extraLarge,
      extraLargeIncreased: extraLargeIncreased ?? this.extraLargeIncreased,
      extraExtraLarge: extraExtraLarge ?? this.extraExtraLarge,
    );
  }

  @override
  AppShapes lerp(covariant AppShapes? other, double t) {
    if (other == null) return this;
    return AppShapes(
      extraSmall: BorderRadius.lerp(extraSmall, other.extraSmall, t)!,
      small: BorderRadius.lerp(small, other.small, t)!,
      medium: BorderRadius.lerp(medium, other.medium, t)!,
      large: BorderRadius.lerp(large, other.large, t)!,
      largeIncreased: BorderRadius.lerp(largeIncreased, other.largeIncreased, t)!,
      extraLarge: BorderRadius.lerp(extraLarge, other.extraLarge, t)!,
      extraLargeIncreased: BorderRadius.lerp(extraLargeIncreased, other.extraLargeIncreased, t)!,
      extraExtraLarge: BorderRadius.lerp(extraExtraLarge, other.extraExtraLarge, t)!,
    );
  }
}
