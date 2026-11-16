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
import 'package:yunx/features/login/ilanzou_login_page.dart';
import 'package:yunx/features/login/lanzou_login_page.dart';
import 'package:yunx/features/login/xunlei_api_login_page.dart';

Widget _wrap(Widget child) => MaterialApp(home: child);

void main() {
  testWidgets('优享版登录页：进入即弹「登录说明」，字段与按钮齐全', (tester) async {
    await tester.pumpWidget(_wrap(const ILanzouLoginPage()));
    await tester.pumpAndSettle();

    // 原版进入页面即展示教程，标题是「登录说明」
    expect(find.text('登录说明'), findsOneWidget);
    expect(find.textContaining('appToken 与设备标识'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();

    expect(find.text('蓝奏云优享版登录'), findsOneWidget);
    expect(find.text('用户名'), findsOneWidget);
    expect(find.text('密码'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '登录'), findsOneWidget);
  });

  testWidgets('蓝奏云登录页：教程 + 账号密码 + 登录', (tester) async {
    await tester.pumpWidget(_wrap(const LanzouLoginPage()));
    await tester.pumpAndSettle();

    expect(find.text('登录说明'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();

    expect(find.text('蓝奏云登录'), findsOneWidget);
    expect(find.text('用户名 / 账号 / 手机号'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '登录'), findsOneWidget);
  });

  testWidgets('迅雷 API 登录页：账号密码 / 短信登录切换，保留网页登录入口', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);;
    final repository = AccountRepository(db);

    await tester.pumpWidget(
      _wrap(XunleiApiLoginPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('迅雷网盘登录'), findsOneWidget);
    expect(find.text('使用迅雷账号登录'), findsOneWidget);
    expect(find.text('手机号 / 邮箱'), findsOneWidget);
    expect(find.text('网页登录（扫码 / 验证码）'), findsOneWidget);
    expect(find.text('未设置密码，点我前往设置'), findsOneWidget);

    await tester.tap(find.text('短信登录'));
    await tester.pumpAndSettle();

    expect(find.text('短信验证码登录'), findsOneWidget);
    // 未发短信前不显示验证码输入框与「验证并登录」
    expect(find.text('验证并登录'), findsNothing);
    expect(find.text('发送验证码'), findsOneWidget);
  });
}
