/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import '../auth/account_repository.dart';
import '../network/c139_api.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'drive_provider.dart';

/// 139 网盘：匿名分享列表 + 登录后分享直链 + 个人网盘。
class C139DriveProvider extends DriveProvider {
  C139DriveProvider({C139Api? api}) : _api = api ?? C139Api();

  final C139Api _api;
  final Map<String, String> _passwords = {};

  @override
  SharePlatform get platform => SharePlatform.c139;

  @override
  bool get supportsGuestBrowse => true;

  /// 分享直链要求登录态（account + authorization），游客只能浏览。
  @override
  bool get supportsGuestDownload => false;

  @override
  bool get supportsCloud => true;

  @override
  bool get supportsUpload => true;

  @override
  bool get supportsShareCreate => true;

  @override
  SharePasscodeMode get sharePasscodeMode => SharePasscodeMode.serverGenerated;

  @override
  bool get supportsShareSave => true;

  @override
  String get rootFid => '/';

  String _dir(String fid) => (fid.isEmpty || fid == '0') ? '/' : fid;

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async {
    final leaked = await _api.getOutLinkPassword(shareId);
    final password = (pwd != null && pwd.isNotEmpty) ? pwd : (leaked ?? '');
    _passwords[shareId] = password;
    final title = await _api.getOutLinkTitle(shareId) ?? shareId;
    return ShareSession(shareId: shareId, stoken: password, title: title);
  }

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async {
    final pca = (dirFid.isEmpty || dirFid == '0') ? 'root' : dirFid;
    final all = <ShareFile>[];
    var begin = 1;
    while (begin <= 20000) {
      final batch = await _api.getShareFiles(
        linkId: session.shareId,
        pcaId: pca,
        passwd: _passwords[session.shareId] ?? session.stoken,
        begin: begin,
        end: begin + 199,
      );
      all.addAll(batch);
      if (batch.length < 200) break;
      begin += 200;
    }
    return all;
  }

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async {
    if (account == null) {
      throw const C139Exception('139 分享下载需要先登录');
    }
    if (file.isDir) {
      throw const C139Exception('139 分享文件夹请先进入再选择文件下载');
    }
    final cookie = account.cookie ?? '';
    final authorization = _authorization(cookie);
    final accountFull = _accountFull(cookie);
    if (authorization == null || accountFull == null) {
      throw const C139Exception('139 登录信息缺少 authorization 或账号');
    }
    final link = await _api.getShareDownloadLink(
      coId: file.fid,
      linkId: session.shareId,
      account: accountFull,
      authorization: authorization,
    );
    return DownloadLink(
      fid: link.fid,
      fileName: file.name.isEmpty ? link.fileName : file.name,
      url: link.url,
      size: link.size == 0 ? file.size : link.size,
      cookie: '',
    );
  }

  @override
  Future<void> saveShareFile({
    required Account account,
    required ShareSession session,
    required ShareFile file,
    required String toDirFid,
  }) async {
    final cookie = account.cookie ?? '';
    final authorization = _authorization(cookie);
    final accountFull = _accountFull(cookie);
    if (authorization == null || accountFull == null) {
      throw const C139Exception('139 登录信息缺少 authorization 或账号');
    }
    final taskId = await _api.createTransferTask(
      coIds: [file.fid],
      toFolderId: _dir(toDirFid),
      linkId: session.shareId,
      account: accountFull,
      authorization: authorization,
    );
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      final mapping = await _api.queryTransferTask(
        taskId: taskId,
        account: accountFull,
        authorization: authorization,
      );
      if (mapping[file.fid]?.isNotEmpty == true) return;
    }
    throw const C139Exception('转存超时，请稍后重试');
  }

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '/',
  }) => _api.listCloudFiles(
    parentFileId: _dir(dirFid),
    cookie: account.cookie ?? '',
  );

  @override
  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) async {
    final link = await _api.getDownloadUrl(
      fileId: file.fid,
      cookie: account.cookie ?? '',
    );
    return DownloadLink(
      fid: link.fid,
      fileName: link.fileName.isEmpty ? file.name : link.fileName,
      url: link.url,
      size: link.size == 0 ? file.size : link.size,
      cookie: '',
    );
  }

  @override
  Future<void> createFolder({
    required Account account,
    required String parentFid,
    required String name,
  }) async {
    await _api.createDir(
      parentFileId: _dir(parentFid),
      name: name,
      cookie: account.cookie ?? '',
    );
  }

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) => _api.renameFile(
    fileId: file.fid,
    newName: newName,
    cookie: account.cookie ?? '',
  );

  @override
  Future<void> moveFiles({
    required Account account,
    required List<ShareFile> files,
    required String toDirFid,
  }) => _api.moveFiles(
    fileIds: [for (final file in files) file.fid],
    toParentFileId: _dir(toDirFid),
    cookie: account.cookie ?? '',
  );

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) => _api.deleteFiles(
    fileIds: [for (final file in files) file.fid],
    cookie: account.cookie ?? '',
  );

  @override
  Future<ShareInfo> createShare({
    required Account account,
    required List<ShareFile> files,
    required String title,
    required bool withPassword,
    required String passcode,
    required int expiredType,
  }) {
    final period = switch (expiredType) {
      2 => 1,
      3 => 7,
      4 => 30,
      _ => null,
    };
    return _api.createShare(
      files: files,
      period: period,
      title: title,
      cookie: account.cookie ?? '',
    );
  }

  @override
  Future<QuotaInfo?> getQuota({required Account account}) =>
      _api.getQuota(cookie: account.cookie ?? '');

  @override
  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) async {
    final cookie = account.cookie ?? '';
    if (cookie.isEmpty) {
      throw const C139Exception('请先登录移动云盘');
    }
    await _api.upload(io: io, parentFileId: _dir(parentFid), cookie: cookie);
  }

  @override
  void dispose() => _api.dispose();

  String? _authorization(String cookie) {
    for (final part in cookie.split(';')) {
      final value = part.trim();
      if (value.startsWith('authorization=')) {
        final auth = value.substring('authorization='.length);
        if (auth.isNotEmpty) return auth;
      }
    }
    return null;
  }

  String? _accountFull(String cookie) {
    for (final part in cookie.split(';')) {
      final value = part.trim();
      if (value.startsWith('ORCHES-I-ACCOUNT-ENCRYPT=')) {
        try {
          final decoded = utf8.decode(
            base64.decode(value.substring('ORCHES-I-ACCOUNT-ENCRYPT='.length)),
          );
          if (decoded.isNotEmpty) return decoded;
        } catch (_) {
          // 继续
        }
      }
    }
    final auth = _authorization(cookie);
    if (auth != null) {
      try {
        final decoded = utf8.decode(
          base64.decode(auth.replaceFirst('Basic', '').trim()),
        );
        final parts = decoded.split(':');
        if (parts.length > 1 && parts[1].isNotEmpty) return parts[1];
      } catch (_) {
        // 继续
      }
    }
    for (final part in cookie.split(';')) {
      final value = part.trim();
      if (value.startsWith('Login_UserNumber=')) {
        final account = value.substring('Login_UserNumber='.length);
        if (account.isNotEmpty) return account;
      }
    }
    return null;
  }
}
