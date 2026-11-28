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
import 'package:yunx/data/upload/upload_io.dart';
import 'package:yunx/data/upload/upload_models.dart';
import 'package:yunx/features/drive/cloud_drive_page.dart';

class _UploadProvider extends DriveProvider {
  @override
  SharePlatform get platform => SharePlatform.quark;

  @override
  bool get supportsCloud => true;

  @override
  bool get supportsUpload => true;

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '0',
  }) async => const [];

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async => const ShareSession(shareId: 's', stoken: 't', title: '');

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async => const [];

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async => throw UnimplementedError();

  @override
  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) async {}
}

Account _account() => Account(
  id: 'quark:1',
  platform: 'quark',
  nickname: '夸克',
  remark: '',
  isPrimary: true,
  kind: CredentialKind.cookie,
  credential: const {'cookie': 'a=b'},
  status: AccountStatus.active,
  updatedAt: DateTime(2026),
);

void main() {
  testWidgets('网盘页新建菜单包含上传文件', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CloudDrivePage(
          provider: _UploadProvider(),
          account: _account(),
          platform: SharePlatform.quark,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('新建文件夹'), findsOneWidget);
    expect(find.text('上传文件'), findsOneWidget);
  });
}
