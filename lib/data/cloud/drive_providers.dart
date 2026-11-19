/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../auth/account_repository.dart';
import '../network/share_platform.dart';
import 'drive_provider.dart';
import 'baidu_drive_provider.dart';
import 'c139_drive_provider.dart';
import 'guangya_drive_provider.dart';
import 'ilanzou_drive_provider.dart';
import 'lanzou_drive_provider.dart';
import 'pan115_drive_provider.dart';
import 'pan123_drive_provider.dart';
import 'quark_drive_provider.dart';
import 'uc_drive_provider.dart';
import 'xunlei_drive_provider.dart';

/// 平台 → 能力的入口。尚未接入的平台返回 null，UI 显示明确提示而不是假装可用。
DriveProvider? createDriveProvider(
  SharePlatform platform, {
  AccountRepository? repository,
}) {
  return switch (platform) {
    SharePlatform.quark => QuarkDriveProvider(repository: repository),
    SharePlatform.uc => UCDriveProvider(repository: repository),
    SharePlatform.guangya => GuangYaDriveProvider(),
    SharePlatform.ilanzou => ILanzouDriveProvider(),
    SharePlatform.pan123 => Pan123DriveProvider(),
    SharePlatform.baidu => BaiduDriveProvider(),
    SharePlatform.c139 => C139DriveProvider(),
    SharePlatform.xunlei => XunleiDriveProvider(repository: repository),
    SharePlatform.pan115 => Pan115DriveProvider(),
    SharePlatform.lanzou => LanzouDriveProvider(),
    _ => null,
  };
}
