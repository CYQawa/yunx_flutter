/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/features/drive/account_sheet.dart';
import 'package:yunx/features/login/login_copy.dart';
import 'package:yunx/features/login/login_dialogs.dart';
import 'package:yunx/features/login/login_registry.dart';

void main() {
  late AppDatabase db;
  late AccountRepository repository;

  setUp(() {
    db = AppDatabase.memory();
    repository = AccountRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('账号弹窗显示 Cookie 并能复制', (tester) async {
    final cookie = '__pus=abc; __puus=${'x' * 220}';
    await repository.upsert(
      id: 'quark:1',
      platform: 'quark',
      nickname: '测试号',
      kind: CredentialKind.cookie,
      credential: {'cookie': cookie},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountSheet(
            spec: loginSpecFor('quark')!,
            repository: repository,
            onAddAccount: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录信息'), findsOneWidget);
    // 超过 200 字截断，出现「展开全部」
    expect(find.text('展开全部'), findsOneWidget);
    expect(find.text('账号（1）'), findsOneWidget);
    expect(find.text('主账号'), findsOneWidget);

    await tester.tap(find.text('展开全部'));
    await tester.pumpAndSettle();
    expect(find.text('收起'), findsOneWidget);

    await tester.tap(find.text('复制'));
    await tester.pump();
    expect(find.text('Cookie 已复制'), findsOneWidget);
  });

  testWidgets('Token 平台复制提示是「Token 已复制」', (tester) async {
    await repository.upsert(
      id: 'xunlei:1',
      platform: 'xunlei',
      nickname: '迅雷用户',
      kind: CredentialKind.token,
      credential: {'accessToken': 'abc.def.ghi', 'refreshToken': 'r'},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountSheet(
            spec: loginSpecFor('xunlei')!,
            repository: repository,
            onAddAccount: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('复制'));
    await tester.pump();
    expect(find.text('Token 已复制'), findsOneWidget);
  });

  testWidgets('登录页进入即弹教程，光鸭/优享版是「登录说明」', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const LoginTutorialDialog(
                  copy: ilanzouLoginCopy,
                  platformName: '蓝奏云优享版',
                ),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('登录说明'), findsOneWidget);
  });
}
