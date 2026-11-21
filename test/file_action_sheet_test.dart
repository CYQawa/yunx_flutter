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
import 'package:yunx/data/cloud/drive_provider.dart';
import 'package:yunx/data/network/quark_models.dart';
import 'package:yunx/data/network/share_platform.dart';
import 'package:yunx/features/drive/cloud_drive_page.dart';

class _FakeProvider extends DriveProvider {
  String? movedTo;
  String? renamedTo;
  bool deleted = false;
  ShareInfo? shared;

  final List<ShareFile> root = [
    const ShareFile(
      fid: 'd1',
      name: '子目录',
      size: 0,
      isDir: true,
      fidToken: '',
      updatedAt: '',
    ),
    const ShareFile(
      fid: 'f1',
      name: '电影.mp4',
      size: 4096,
      isDir: false,
      fidToken: 'ft1',
      updatedAt: '',
    ),
  ];

  @override
  SharePlatform get platform => SharePlatform.quark;

  @override
  bool get supportsShareCreate => true;

  @override
  bool get supportsShareSave => true;

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async => const ShareSession(shareId: 's1', stoken: 'st', title: '');

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async => root;

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async => DownloadLink(
    fid: file.fid,
    fileName: file.name,
    url: 'https://example.com/file',
    size: file.size,
    cookie: '',
  );

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '0',
  }) async => root;

  @override
  Future<void> moveFiles({
    required Account account,
    required List<ShareFile> files,
    required String toDirFid,
  }) async => movedTo = toDirFid;

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) async => renamedTo = newName;

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) async => deleted = true;

  @override
  Future<ShareInfo> createShare({
    required Account account,
    required List<ShareFile> files,
    required String title,
    required bool withPassword,
    required String passcode,
    required int expiredType,
  }) async {
    final info = ShareInfo(
      shareUrl: 'https://example.com/s/1',
      passcode: withPassword ? passcode : '',
      pwdId: 's1',
      title: title,
      expiredType: expiredType,
    );
    shared = info;
    return info;
  }
}

Account _account() => Account(
  id: 'quark:1',
  platform: 'quark',
  nickname: '夸克',
  remark: '',
  isPrimary: true,
  kind: CredentialKind.cookie,
  credential: const {'cookie': '__pus=a; __puus=b'},
  status: AccountStatus.active,
  updatedAt: DateTime(2026),
);

Future<void> _openActions(WidgetTester tester) async {
  await tester.tap(find.text('电影.mp4'));
  await tester.pumpAndSettle();
  expect(find.text('下载'), findsOneWidget);
  expect(find.text('重命名'), findsOneWidget);
  expect(find.byType(BottomSheet), findsOneWidget);
}

void main() {
  testWidgets('二级菜单在同一底部弹窗内切换：重命名/移动/删除', (tester) async {
    final provider = _FakeProvider();
    await tester.pumpWidget(
      MaterialApp(
        home: CloudDrivePage(
          provider: provider,
          account: _account(),
          platform: SharePlatform.quark,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _openActions(tester);
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    expect(find.text('确认重命名'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.enterText(find.byType(TextField), '新电影.mp4');
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认重命名'));
    await tester.pumpAndSettle();
    expect(provider.renamedTo, '新电影.mp4');
    expect(find.byType(BottomSheet), findsNothing);

    await _openActions(tester);
    await tester.tap(find.text('移动到'));
    await tester.pumpAndSettle();
    expect(find.text('移动到此处'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.text('子目录').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('移动到此处'));
    await tester.pumpAndSettle();
    expect(provider.movedTo, 'd1');

    await _openActions(tester);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('确定要删除「电影.mp4」 吗？'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();
    expect(provider.deleted, isTrue);
  });

  testWidgets('分享二级菜单创建成功后返回分享结果', (tester) async {
    final provider = _FakeProvider();
    await tester.pumpWidget(
      MaterialApp(
        home: CloudDrivePage(
          provider: provider,
          account: _account(),
          platform: SharePlatform.quark,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _openActions(tester);
    await tester.tap(find.text('分享'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, '创建分享'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);

    await tester.tap(find.text('设置提取码'));
    await tester.pumpAndSettle();
    expect(find.text('4 位提取码'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '创建分享'));
    await tester.pumpAndSettle();

    expect(provider.shared, isNotNull);
    expect(find.text('分享已创建'), findsOneWidget);
    expect(find.textContaining('https://example.com/s/1'), findsOneWidget);
  });
  testWidgets('横屏矮屏移动：底部确认按钮始终可见可点', (tester) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final provider = _FakeProvider();
    await tester.pumpWidget(
      MaterialApp(
        home: CloudDrivePage(
          provider: provider,
          account: _account(),
          platform: SharePlatform.quark,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _openActions(tester);
    await tester.ensureVisible(find.text('移动到'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移动到'));
    await tester.pumpAndSettle();

    final confirm = find.widgetWithText(FilledButton, '移动到此处');
    expect(confirm, findsOneWidget);
    expect(tester.getBottomRight(confirm).dy, lessThanOrEqualTo(360));

    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(provider.movedTo, '0');
    expect(find.byType(BottomSheet), findsNothing);
  });
}
