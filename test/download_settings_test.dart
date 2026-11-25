import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/features/settings/download_settings_page.dart';

void main() {
  testWidgets('下载设置展示 Gopeed 与目录，并能修改通用线程数', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();

    await tester.pumpWidget(
      AppSettingsScope(
        settings: settings,
        child: const MaterialApp(home: DownloadSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gopeed'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.text('通用'), findsOneWidget);
    expect(find.text('夸克网盘'), findsOneWidget);

    await tester.tap(find.text('通用'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('16 线程'));
    await tester.pumpAndSettle();

    expect(settings.downloadThreads, 16);
    expect(find.text('已设置为 16 线程'), findsOneWidget);
  });
}
