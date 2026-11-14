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
  static const String version = '1.3.1';

  /// versionCode
  static const int buildNumber = 15;

  static const String license = 'AGPL-3.0';
  static const String copyright = 'Copyright (C) 2026 CYQawa';
}

/// 迁移阶段。
enum MigrationStage {
  scaffold(
    id: 'P0',
    title: '工程骨架',
    summary: 'Flutter 工程初始化 · 主题基础 · 包名与版本对齐',
    done: true,
  ),
  foundation(
    id: 'P1',
    title: '地基',
    summary: '主题 · 导航 · 5 语言 i18n · 本地库 · HTTP 层 · 分享链接识别',
  ),
  parsers(
    id: 'P2',
    title: '解析器',
    summary: '10 个网盘 + 7 个视频站的链接解析与直链获取',
  ),
  engine(
    id: 'P3',
    title: '下载引擎',
    summary: '内置 Gopeed 内核',
  ),
  screens(
    id: 'P4',
    title: '界面',
    summary: '解析入口 → 下载管理 → 网盘浏览 → 设置 / 关于',
  ),
  polish(
    id: 'P5',
    title: '收尾',
    summary: '应用内更新 · 公告 · 预览 · 备份 · 逐屏对照验收',
  );

  const MigrationStage({
    required this.id,
    required this.title,
    required this.summary,
    this.done = false,
  });

  final String id;
  final String title;
  final String summary;
  final bool done;
}
