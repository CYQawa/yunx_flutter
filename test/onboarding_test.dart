/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/system/permissions_client.dart';
import 'package:yunx/features/onboarding/onboarding_page.dart';

class _FakePermissions extends PermissionsClient {
  _FakePermissions({required this.snapshot});

  PermissionSnapshot snapshot;
  int storageRequests = 0;
  int notificationRequests = 0;

  @override
  Future<PermissionSnapshot> status() async => snapshot;

  @override
  Future<void> requestStorage() async {
    storageRequests++;
    snapshot = PermissionSnapshot(
      sdkInt: snapshot.sdkInt,
      storageRequired: snapshot.storageRequired,
      storageGranted: true,
      notificationsEnabled: snapshot.notificationsEnabled,
      canRequestNotifications: snapshot.canRequestNotifications,
      batteryIgnored: snapshot.batteryIgnored,
    );
  }

  @override
  Future<void> requestNotifications() async {
    notificationRequests++;
    snapshot = PermissionSnapshot(
      sdkInt: snapshot.sdkInt,
      storageRequired: snapshot.storageRequired,
      storageGranted: snapshot.storageGranted,
      notificationsEnabled: true,
      canRequestNotifications: false,
      batteryIgnored: snapshot.batteryIgnored,
    );
  }
}

PermissionSnapshot _storageRequiredSnapshot() => const PermissionSnapshot(
  sdkInt: 28,
  storageRequired: true,
  storageGranted: false,
  notificationsEnabled: false,
  canRequestNotifications: false,
  batteryIgnored: false,
);

Future<void> _pumpPage(
  WidgetTester tester,
  _FakePermissions permissions,
  void Function() onFinished,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: OnboardingPage(
        permissions: permissions,
        onFinish: () async => onFinished(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 120));
}

void main() {
  testWidgets('欢迎页三页与协议文案完整，点击下一步可翻页', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var finished = false;
    await _pumpPage(
      tester,
      _FakePermissions(snapshot: _storageRequiredSnapshot()),
      () => finished = true,
    );

    expect(find.text('云析'), findsOneWidget);
    expect(find.text('YunX · v1.0.0-beta'), findsOneWidget);
    expect(find.text('10 大网盘'), findsOneWidget);
    expect(find.text('QQ 群 635207650'), findsOneWidget);

    await tester.tap(find.text('下一步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.text('用户协议'), findsOneWidget);
    expect(find.text('免责声明'), findsOneWidget);
    expect(find.text('开源协议'), findsOneWidget);
    expect(
      find.text('本项目基于 GNU AGPL-3.0 协议开源，源码公开于 github.com/CYQawa/YunX。'),
      findsOneWidget,
    );
    expect(finished, isFalse);

    await tester.tap(find.text('下一步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.text('权限准备'), findsOneWidget);
    expect(find.text('通知权限'), findsOneWidget);
    expect(find.text('后台运行'), findsOneWidget);
    expect(find.text('存储权限'), findsOneWidget);
  });

  testWidgets('Android 9 未授权存储时不能开始使用，授权后可以完成', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var finished = 0;
    final permissions = _FakePermissions(snapshot: _storageRequiredSnapshot());
    await _pumpPage(tester, permissions, () => finished++);

    await tester.tap(find.text('下一步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(find.text('下一步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));

    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '开始使用'))
          .onPressed,
      isNull,
    );

    await tester.tap(find.text('授权'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(permissions.storageRequests, 1);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '开始使用'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('开始使用'));
    await tester.pump();
    expect(finished, 1);
  });

  testWidgets('Android 10+ 无需存储权限，可以直接开始使用', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final permissions = _FakePermissions(
      snapshot: const PermissionSnapshot(
        sdkInt: 33,
        storageRequired: false,
        storageGranted: true,
        notificationsEnabled: false,
        canRequestNotifications: true,
        batteryIgnored: false,
      ),
    );
    await _pumpPage(tester, permissions, () {});

    await tester.tap(find.text('下一步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(find.text('下一步'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));

    expect(find.text('无需授权'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '开始使用'))
          .onPressed,
      isNotNull,
    );
  });
}
