/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/log/app_log.dart';

void main() {
  test('崩溃日志写入、读取并清空', () async {
    final dir = await Directory.systemTemp.createTemp('yunx-log-test');
    addTearDown(() => dir.delete(recursive: true));
    await AppLog.instance.init(directory: dir);
    AppLog.instance.error(
      '测试崩溃',
      error: StateError('boom'),
      stack: StackTrace.current,
    );

    final text = await AppLog.instance.readAll();
    expect(text, contains('测试崩溃'));
    expect(text, contains('boom'));
    expect(text, contains('yunx.log'));

    await AppLog.instance.clear();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final cleared = await AppLog.instance.readAll();
    expect(cleared, contains('日志已清空'));
  });
}
