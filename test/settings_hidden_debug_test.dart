import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/network/network_tls.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/features/settings/settings_page.dart';

void main() {
  testWidgets('长按关于云析可打开隐藏崩溃测试并调用注入回调', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    addTearDown(() => NetworkTls.allowBadCertificates = false);
    var crashes = 0;

    await tester.pumpWidget(
      AppSettingsScope(
        settings: settings,
        child: MaterialApp(
          home: Scaffold(
            body: SettingsPage(
              onCrashTest: () async {
                crashes++;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('关于云析'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('关于云析'));
    await tester.pumpAndSettle();
    expect(find.text('隐藏调试'), findsOneWidget);
    expect(find.text('测试崩溃捕获'), findsOneWidget);
    expect(find.text('忽略 SSL 证书'), findsOneWidget);

    final sslSwitch = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(Switch),
    );
    expect(tester.widget<Switch>(sslSwitch).value, isFalse);
    await tester.tap(sslSwitch);
    await tester.pumpAndSettle();
    expect(settings.ignoreSslCert, isTrue);
    expect(NetworkTls.allowBadCertificates, isTrue);
    expect(find.textContaining('已开启'), findsOneWidget);

    await tester.tap(find.text('测试崩溃捕获'));
    await tester.pumpAndSettle();
    expect(crashes, 1);
  });
}
