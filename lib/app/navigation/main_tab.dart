/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

/// 主 Tab。文案暂时写死，等接入多语言后换成资源。
enum MainTab {
  resolve('解析', Icons.link_outlined, Icons.link),
  drive('账号', Icons.account_circle_outlined, Icons.account_circle),
  download('下载', Icons.download_outlined, Icons.download),
  settings('设置', Icons.settings_outlined, Icons.settings);

  const MainTab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
