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
import 'package:yunx/data/auth/bookmark_repository.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/cloud/drive_provider.dart';
import 'package:yunx/data/history/parse_history_repository.dart';
import 'package:yunx/data/network/quark_models.dart';
import 'package:yunx/data/network/share_platform.dart';
import 'package:yunx/features/resolve/share_detail_page.dart';
import 'package:yunx/ui/cloud/share_file_action_sheet.dart';

class _FakeProvider extends DriveProvider {
  _FakeProvider({this.cloudFiles});

  final List<ShareFile>? cloudFiles;

  @override
  SharePlatform get platform => SharePlatform.quark;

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
  }) async => const [
    ShareFile(
      fid: 'd1',
      name: '子目录',
      size: 0,
      isDir: true,
      fidToken: '',
      updatedAt: '',
    ),
    ShareFile(
      fid: 'f1',
      name: '电影.mp4',
      size: 4096,
      isDir: false,
      fidToken: 'ft1',
      updatedAt: '',
    ),
  ];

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
  }) async {
    if (dirFid != '0') return const [];
    final files = cloudFiles;
    if (files != null) return files;
    return const [
      ShareFile(
        fid: 'd1',
        name: '子目录',
        size: 0,
        isDir: true,
        fidToken: '',
        updatedAt: '',
      ),
      ShareFile(
        fid: 'f1',
        name: '电影.mp4',
        size: 4096,
        isDir: false,
        fidToken: 'ft1',
        updatedAt: '',
      ),
    ];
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

const _file = ShareFile(
  fid: 'f1',
  name: '电影.mp4',
  size: 4096,
  isDir: false,
  fidToken: 'ft1',
  updatedAt: '',
);

class _Host extends StatefulWidget {
  const _Host({
    required this.account,
    this.provider,
    this.onSave,
    this.onLoginRequired,
  });

  final Account? account;
  final DriveProvider? provider;
  final Future<void> Function(String toDirFid)? onSave;
  final VoidCallback? onLoginRequired;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool downloaded = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showShareFileActionSheet(
                context,
                file: _file,
                provider: widget.provider ?? _FakeProvider(),
                account: widget.account,
                onDownload: () => setState(() => downloaded = true),
                onDownloadFolder: () {},
                onPreview: () {},
                onSave: widget.onSave,
                onLoginRequired: widget.onLoginRequired,
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
  }
}

void main() {
  testWidgets('分享弹窗只有下载/预览/转存，转存目录选择在原弹窗内', (tester) async {
    String? savedTo;
    await tester.pumpWidget(
      _Host(account: _account(), onSave: (target) async => savedTo = target),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(find.text('下载'), findsOneWidget);
    expect(find.text('在线预览'), findsOneWidget);
    expect(find.text('转存'), findsOneWidget);
    expect(find.text('收藏分享'), findsNothing);
    expect(find.text('关闭'), findsNothing);
    expect(find.byType(BottomSheet), findsOneWidget);

    await tester.tap(find.text('转存'));
    await tester.pumpAndSettle();

    expect(find.text('转存到夸克网盘'), findsOneWidget);
    expect(find.text('根目录'), findsOneWidget);
    expect(find.text('子目录'), findsOneWidget);
    expect(find.text('电影.mp4'), findsOneWidget); // 标题里的文件名
    expect(find.byType(BottomSheet), findsOneWidget);

    await tester.tap(find.text('子目录'));
    await tester.pumpAndSettle();
    expect(find.text('转存到此目录（子目录）'), findsOneWidget);

    await tester.tap(find.text('转存到此目录（子目录）'));
    await tester.pumpAndSettle();

    expect(savedTo, 'd1');
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('未登录点转存：关闭弹窗并提示登录', (tester) async {
    var loginAsked = false;
    await tester.pumpWidget(
      _Host(account: null, onLoginRequired: () => loginAsked = true),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('转存'));
    await tester.pumpAndSettle();

    expect(loginAsked, isTrue);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('分享页收藏在 AppBar，文件弹窗不再放收藏/关闭', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    await tester.pumpWidget(
      MaterialApp(
        home: ShareDetailPage(
          platform: SharePlatform.quark,
          shareId: 'share1',
          provider: _FakeProvider(),
          bookmarks: BookmarkRepository(db),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('收藏'), findsOneWidget);
    expect(find.byTooltip('刷新'), findsNothing);

    await tester.tap(find.byTooltip('收藏'));
    await tester.pumpAndSettle();
    expect(find.text('收藏分享'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('电影.mp4'));
    await tester.pumpAndSettle();
    expect(find.text('下载'), findsOneWidget);
    expect(find.text('转存'), findsOneWidget);
    expect(find.text('收藏分享'), findsNothing);
    expect(find.text('关闭'), findsNothing);
  });
  testWidgets('分享加载成功后写入解析历史', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final history = ParseHistoryRepository(db);
    await tester.pumpWidget(
      MaterialApp(
        home: ShareDetailPage(
          platform: SharePlatform.quark,
          shareId: 'share1',
          pwd: 'a1B2',
          provider: _FakeProvider(),
          history: history,
          shareUrl: 'https://pan.quark.cn/s/share1',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final entries = await history.all();
    expect(entries, hasLength(1));
    expect(entries.single.title, '夸克网盘分享');
    expect(entries.single.link, 'https://pan.quark.cn/s/share1');
    expect(entries.single.pwd, 'a1B2');
    expect(entries.single.detail, '2 项文件');
  });

  testWidgets('横屏矮屏转存：底栏固定可见，文件夹列表独立滚动', (tester) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    String? savedTo;
    final provider = _FakeProvider(
      cloudFiles: [
        for (var i = 1; i <= 12; i++)
          ShareFile(
            fid: 'd$i',
            name: '目录 ${i.toString().padLeft(2, '0')}',
            size: 0,
            isDir: true,
            fidToken: '',
            updatedAt: '',
          ),
      ],
    );
    await tester.pumpWidget(
      _Host(
        account: _account(),
        provider: provider,
        onSave: (target) async => savedTo = target,
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('转存'));
    await tester.pumpAndSettle();

    final confirm = find.widgetWithText(FilledButton, '转存到此目录（根目录）');
    expect(confirm, findsOneWidget);
    expect(tester.getBottomRight(confirm).dy, lessThanOrEqualTo(360));

    await tester.scrollUntilVisible(
      find.text('目录 12'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('目录 12'), findsOneWidget);
    expect(confirm, findsOneWidget);

    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(savedTo, '0');
    expect(find.byType(BottomSheet), findsNothing);
  });
}
