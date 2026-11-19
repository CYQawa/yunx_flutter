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
  test('分享转存能力矩阵：除原版明确不支持的蓝奏外全部实现', () {
    for (final platform in SharePlatform.values) {
      final provider = createDriveProvider(platform);
      if (provider == null) continue;
      addTearDown(provider.dispose);
      if (platform == SharePlatform.lanzou) {
        expect(provider.supportsShareSave, isFalse);
        expect(provider.shareSaveUnsupportedReason, '蓝奏分享暂不支持直接转存，请下载后上传');
      } else {
        expect(
          provider.supportsShareSave,
          isTrue,
          reason: '${platform.displayName} 应支持分享转存',
        );
      }
    }
  });
}
