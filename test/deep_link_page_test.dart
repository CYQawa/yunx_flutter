/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/auth/bookmark_repository.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/data/system/deep_links.dart';
import 'package:yunx/features/resolve/resolve_page.dart';

void main() {
  testWidgets('外部链接进入解析页后填入输入框并尝试解析', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setClipboardSuggestEnabled(false);

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final incoming = IncomingLinkController();
    addTearDown(incoming.dispose);
    await tester.pumpWidget(
      AppSettingsScope(
        settings: settings,
        child: MaterialApp(
          home: Scaffold(
            body: ResolvePage(
              repository: AccountRepository(db),
              bookmarks: BookmarkRepository(db),
              incomingLinks: incoming,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    incoming.open(
      const IncomingLink(
        text: 'https://example.com/not-supported',
        source: 'link',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields.first.controller?.text, 'https://example.com/not-supported');
    expect(find.text('没识别到支持的链接'), findsOneWidget);
  });
}
