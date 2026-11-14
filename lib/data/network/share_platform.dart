/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 网盘平台。
///
/// [displayName] 给界面直接用，不要在 UI 层再写一份 when。
/// 接入多语言后改成从本地化资源取。
enum SharePlatform {
  quark('夸克网盘'),
  uc('UC 网盘'),
  xunlei('迅雷网盘'),
  baidu('百度网盘'),
  c139('139 网盘'),
  pan123('123 云盘'),
  pan115('115 网盘'),
  guangya('光鸭云盘'),
  ilanzou('蓝奏云优享版'),
  lanzou('蓝奏云'),
  github('GitHub');

  const SharePlatform(this.displayName);

  final String displayName;
}
