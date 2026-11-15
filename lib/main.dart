/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'data/auth/account_repository.dart';
import 'data/auth/legacy_migrator.dart';
import 'data/db/app_database.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final database = AppDatabase.open();
  final repository = AccountRepository(database);

  // 旧版（Kotlin）数据库一次性导入，后台执行、失败不影响启动
  unawaited(LegacyMigrator(database, repository).runIfNeeded());

  runApp(YunXApp(repository: repository));
}
