import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/features/settings/download_settings_page.dart';

void main() {
  testWidgets('其他下载设置页可调整并发任务与通知样式', (tester) async {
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

    expect(find.text('最大同时下载任务数'), findsOneWidget);
    expect(find.text('查看引擎状态'), findsOneWidget);
    expect(find.text('通知栏下载进度'), findsOneWidget);
    expect(find.text('锁屏后保持下载'), findsOneWidget);
    expect(find.text('下载线程'), findsNothing);
    expect(find.text('保存位置'), findsNothing);
    expect(find.byIcon(Icons.trending_up), findsNothing);

    await tester.tap(find.text('最大同时下载任务数'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5 个任务'));
    await tester.pumpAndSettle();
    expect(settings.maxConcurrentDownloads, 5);

    await tester.tap(find.text('通知栏下载进度'));
    await tester.pumpAndSettle();
    expect(settings.notificationShowSpeed, isFalse);

    await tester.tap(find.text('查看引擎状态'));
    await tester.pumpAndSettle();
    expect(find.text('引擎状态'), findsOneWidget);
    expect(find.text('未启动'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
  });
}
