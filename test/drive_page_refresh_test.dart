import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/features/drive/drive_page.dart';

void main() {
  testWidgets('网盘页提供下拉刷新入口，未登录时不请求配额', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await tester.pumpWidget(
      MaterialApp(home: DrivePage(repository: AccountRepository(db))),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.textContaining('长按卡片可拖动排序'), findsOneWidget);
    expect(find.text('未登录'), findsWidgets);
  });
}
