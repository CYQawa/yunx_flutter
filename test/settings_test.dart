/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/network/network_tls.dart';
import 'package:yunx/data/network/quark_models.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/features/settings/settings_page.dart';
import 'package:yunx/ui/cloud/cloud_widgets.dart';

ShareFile _file(String name) => ShareFile(
  fid: 'f1',
  name: name,
  size: 1024,
  isDir: false,
  fidToken: 'ft1',
  updatedAt: '',
  thumbnail: const FileThumbnail(url: 'https://example.com/thumb.jpg'),
);

Widget _leading(AppSettings settings, ShareFile file) {
  return AppSettingsScope(
    settings: settings,
    child: MaterialApp(
      home: Scaffold(
        body: Center(child: CloudFileLeading(file: file)),
      ),
    ),
  );
}

void main() {
  test('忽略 SSL 证书默认关闭，开启后落库并重新读取', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    addTearDown(() => NetworkTls.allowBadCertificates = false);

    final settings = AppSettings(db);
    await settings.load();
    expect(settings.ignoreSslCert, isFalse);
    expect(NetworkTls.allowBadCertificates, isFalse);

    await settings.setIgnoreSslCert(true);
    expect(settings.ignoreSslCert, isTrue);
    expect(NetworkTls.allowBadCertificates, isTrue);

    final reloaded = AppSettings(db);
    await reloaded.load();
    expect(reloaded.ignoreSslCert, isTrue);
    expect(NetworkTls.allowBadCertificates, isTrue);
  });

  test('列表缩略图设置：默认开启、关闭后落库并重新读取', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    final settings = AppSettings(db);
    await settings.load();
    expect(settings.cloudThumbnails, isTrue);
    expect(settings.loaded, isTrue);

    await settings.setCloudThumbnails(false);
    expect(settings.cloudThumbnails, isFalse);

    final row = await (db.select(
      db.settings,
    )..where((t) => t.key.equals(AppSettings.cloudThumbnailsKey))).getSingle();
    expect(row.value, 'false');

    final reloaded = AppSettings(db);
    await reloaded.load();
    expect(reloaded.cloudThumbnails, isFalse);
  });

  testWidgets('设置页开关写入 AppSettings 并即时更新说明', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();

    await tester.pumpWidget(
      AppSettingsScope(
        settings: settings,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('列表缩略图'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final tile = find
        .ancestor(of: find.text('列表缩略图'), matching: find.byType(InkWell))
        .first;
    final toggle = find.descendant(of: tile, matching: find.byType(Switch));
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(find.textContaining('图片文件在列表里显示小图'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(settings.cloudThumbnails, isFalse);
    expect(find.textContaining('已关闭，列表只显示文件图标'), findsOneWidget);
    final row = await (db.select(
      db.settings,
    )..where((t) => t.key.equals(AppSettings.cloudThumbnailsKey))).getSingle();
    expect(row.value, 'false');
  });

  testWidgets('缩略图关闭或非图片时不构建 Image，不取图', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setCloudThumbnails(false);

    await tester.pumpWidget(_leading(settings, _file('照片.JPG')));
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.insert_drive_file_outlined), findsOneWidget);

    await settings.setCloudThumbnails(true);
    await tester.pumpWidget(_leading(settings, _file('说明.txt')));
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.insert_drive_file_outlined), findsOneWidget);
  });
}
