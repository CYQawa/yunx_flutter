/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/cloud/drive_providers.dart';
import 'package:yunx/data/network/share_platform.dart';

void main() {
  test('十个网盘全部支持上传', () {
    final platforms = <SharePlatform>[];
    for (final platform in SharePlatform.values) {
      final provider = createDriveProvider(platform);
      if (provider == null) continue;
      addTearDown(provider.dispose);
      platforms.add(platform);
      expect(
        provider.supportsUpload,
        isTrue,
        reason: '${platform.displayName} 应支持上传',
      );
    }
    expect(platforms.length, 10);
  });
}
