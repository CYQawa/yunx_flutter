/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 应用信息，版本号与 pubspec.yaml 保持一致。
class AppInfo {
  const AppInfo._();

  static const String name = '云析';
  static const String nameEn = 'YunX';
  static const String displayName = '$name · $nameEn';

  /// versionName
  static const String version = '1.0.0-beta';

  /// versionCode
  static const int buildNumber = 1;

  static const String license = 'AGPL-3.0';
  static const String copyright = 'Copyright (C) 2026 CYQawa';
}
