import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/features/settings/download_threads_page.dart';

void main() {
  testWidgets('下载线程页只展示线程设置，并可设置到 512', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();

    await tester.pumpWidget(
      AppSettingsScope(
        settings: settings,
        child: const MaterialApp(home: DownloadThreadsPage()),
      ),
    );
    await tester.pumpAndSettle();

    final cards = tester.widgetList<Card>(find.byType(Card));
    expect(cards, isNotEmpty);
    expect(cards.every((card) => card.elevation == 0), isTrue);
    expect(find.text('Gopeed'), findsNothing);
    expect(find.text('Download'), findsNothing);
    expect(find.text('通用'), findsOneWidget);
    expect(find.text('夸克网盘'), findsOneWidget);

    await tester.tap(find.text('通用'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('512 线程'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('512 线程'));
    await tester.pumpAndSettle();

    expect(settings.downloadThreads, 512);
    expect(find.text('已设置为 512 线程'), findsOneWidget);
  });
}
