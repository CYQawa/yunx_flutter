/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/theme/app_theme.dart';
import 'data/auth/account_repository.dart';
import 'data/auth/legacy_migrator.dart';
import 'data/auth/xunlei_token_service.dart';
import 'data/db/app_database.dart';
import 'data/log/app_log.dart';
import 'data/network/network_tls.dart';
import 'data/network/pan123_device_id.dart';
import 'data/system/deep_links.dart';
import 'features/player/media_player_bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    // 内容画到状态栏 / 导航栏下面：显式开启 edge-to-edge，配合顶层
    // AnnotatedRegion 的透明系统栏样式，避免部分设备显示黑色状态栏。
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    SystemChrome.setSystemUIOverlayStyle(systemBarStyleFor(Brightness.light));
  }
  installNetworkTlsOverrides();
  await AppLog.instance.init();
  MediaPlayerBootstrap.ensureInitialized();
  unawaited(DeepLinkService.instance.start());

  FlutterError.onError = (details) {
    AppLog.instance.error(
      'Flutter 框架异常',
      error: details.exception,
      stack: details.stack,
    );
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.instance.error('未捕获异常', error: error, stack: stack);
    return false;
  };

  runZonedGuarded(
    () async {
      final database = AppDatabase.open();
      final repository = AccountRepository(database);
      await Pan123DeviceId.install(database);

      // 旧版（Kotlin）数据库一次性导入，后台执行、失败不影响启动；
      // 导入完成后再检查迅雷 token 是否临期并自动续期（未临期不会发请求）。
      unawaited(
        _bootstrap(
          LegacyMigrator(database, repository),
          XunleiTokenService(repository),
        ),
      );

      runApp(YunXApp(repository: repository));
    },
    (error, stack) {
      AppLog.instance.error('Zone 未捕获异常', error: error, stack: stack);
    },
  );
}

Future<void> _bootstrap(
  LegacyMigrator migrator,
  XunleiTokenService tokenService,
) async {
  try {
    await migrator.runIfNeeded();
  } catch (_) {
    // 迁移失败不阻断启动，下次启动会重试
  }
  try {
    await tokenService.refreshExpiring();
  } catch (_) {
    // 续期失败同样留给用户真正使用迅雷时再提示
  }
}
