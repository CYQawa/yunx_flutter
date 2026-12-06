/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/cloud/drive_provider.dart';
import 'package:yunx/data/network/quark_models.dart';
import 'package:yunx/data/network/share_platform.dart';
import 'package:yunx/data/upload/upload_io.dart';
import 'package:yunx/data/upload/upload_models.dart';
import 'package:yunx/data/upload/upload_runner.dart';

class _FakeUploadProvider extends DriveProvider {
  final List<String> uploaded = [];

  @override
  SharePlatform get platform => SharePlatform.quark;

  @override
  bool get supportsUpload => true;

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
  }) async {
    var sent = 0;
    await for (final chunk in io.open()) {
      sent += chunk.length;
      io.progress(UploadPhase.uploading, sent);
    }
    uploaded.add(source.name);
  }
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
  test('上传执行器串行上传文件并在完成后清空进度', () async {
    final dir = await Directory.systemTemp.createTemp('yunx_upload_test');
    addTearDown(() => dir.delete(recursive: true));
    final first = File('${dir.path}/a.txt')..writeAsStringSync('aaaa');
    final second = File('${dir.path}/b.txt')..writeAsStringSync('bbbbbb');
    final provider = _FakeUploadProvider();
    final runner = UploadRunner();
    addTearDown(runner.dispose);

    final outcome = await runner.start(
      provider: provider,
      account: _account(),
      parentFid: '0',
      parentPath: const [],
      sources: [
        UploadSource(
          path: first.path,
          name: 'a.txt',
          size: 4,
          mimeType: 'text/plain',
        ),
        UploadSource(
          path: second.path,
          name: 'b.txt',
          size: 6,
          mimeType: 'text/plain',
        ),
      ],
    );

    expect(outcome.uploaded, 2);
    expect(outcome.failed, 0);
    expect(outcome.cancelled, isFalse);
    expect(provider.uploaded, ['a.txt', 'b.txt']);
    expect(runner.progress, isNull);
    expect(runner.isRunning, isFalse);
  });

  test('上传执行器把中间进度通知给界面', () async {
    final dir = await Directory.systemTemp.createTemp('yunx_upload_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/a.txt')..writeAsStringSync('aaaa');
    final provider = _ChunkedProvider();
    final runner = UploadRunner();
    addTearDown(runner.dispose);
    final sentValues = <int>[];
    runner.addListener(() {
      final progress = runner.progress;
      if (progress != null) sentValues.add(progress.sent);
    });

    final outcome = await runner.start(
      provider: provider,
      account: _account(),
      parentFid: '0',
      parentPath: const [],
      sources: [
        UploadSource(
          path: file.path,
          name: 'a.txt',
          size: 4,
          mimeType: 'text/plain',
        ),
      ],
    );

    expect(outcome.uploaded, 1);
    expect(sentValues, contains(2));
    expect(sentValues, contains(4));
  });

  test('上传执行器首文件失败后停止后续文件', () async {
    final dir = await Directory.systemTemp.createTemp('yunx_upload_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/a.txt')..writeAsStringSync('aaaa');
    final provider = _FailingProvider();
    final runner = UploadRunner();
    addTearDown(runner.dispose);

    final outcome = await runner.start(
      provider: provider,
      account: _account(),
      parentFid: '0',
      parentPath: const [],
      sources: [
        UploadSource(
          path: file.path,
          name: 'a.txt',
          size: 4,
          mimeType: 'text/plain',
        ),
      ],
    );

    expect(outcome.uploaded, 0);
    expect(outcome.failed, 1);
    expect(outcome.error, contains('上传失败'));
  });
}

class _ChunkedProvider extends _FakeUploadProvider {
  @override
  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) async {
    io.progress(UploadPhase.uploading, source.size ~/ 2);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    io.progress(UploadPhase.uploading, source.size);
    uploaded.add(source.name);
  }
}

class _FailingProvider extends _FakeUploadProvider {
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
  }) async {
    throw const UploadException('服务端拒绝上传');
  }
}
