/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:math';

import '../auth/account_repository.dart';
import '../network/quark_api.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import 'drive_provider.dart';

/// 夸克网盘：游客分享直链 + 登录态免转存取链（失败自动回退转存）+ 个人网盘。
class QuarkDriveProvider extends DriveProvider {
  QuarkDriveProvider({QuarkApi? api}) : _api = api ?? QuarkApi();

  final QuarkApi _api;
  final Random _random = Random();

  @override
  SharePlatform get platform => SharePlatform.quark;

  @override
  bool get supportsGuestBrowse => true;

  @override
  bool get supportsGuestDownload => true;

  @override
  bool get supportsCloud => true;

  @override
  bool get supportsShareCreate => true;

  String _cookie(Account? account) => account?.cookie ?? '';

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) =>
      _api.getShareToken(shareId, pwd, cookie: _cookie(account));

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) =>
      _api.getShareFiles(
        shareId: session.shareId,
        stoken: session.stoken,
        pdirFid: dirFid,
        cookie: _cookie(account),
      );

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async {
    final cookie = _cookie(account);
    if (cookie.isEmpty) {
      return _api.getDownloadLink(
        fid: file.fid,
        fidToken: file.fidToken,
        shareId: session.shareId,
        stoken: session.stoken,
      );
    }
    try {
      return await _api.getShareDownloadLinkWithoutSave(
        fid: file.fid,
        fidToken: file.fidToken,
        shareId: session.shareId,
        stoken: session.stoken,
        cookie: cookie,
      );
    } catch (_) {
      // 个别分享类型服务端仍要求先转存；回退到唯一临时子目录，避免转存去重
      return _transferAndLink(session, file, cookie);
    }
  }

  Future<DownloadLink> _transferAndLink(
    ShareSession session,
    ShareFile file,
    String cookie,
  ) async {
    final baseDir = await _api.ensureTempDir(cookie: cookie);
    final subName =
        'tr_${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(1000000)}';
    final subDir = await _api.createFolder(
      name: subName,
      parentFid: baseDir,
      cookie: cookie,
    );
    final taskId = await _api.saveShareFile(
      shareId: session.shareId,
      stoken: session.stoken,
      pdirFid: file.parentFid,
      fid: file.fid,
      fidToken: file.fidToken,
      toPdirFid: subDir,
      cookie: cookie,
    );
    final savedFid = await _api.pollTask(taskId: taskId, cookie: cookie);
    final link = await _api.getCloudDownloadLink(fid: savedFid, cookie: cookie);
    return DownloadLink(
      fid: link.fid,
      fileName: link.fileName.isEmpty ? file.name : link.fileName,
      url: link.url,
      size: link.size == 0 ? file.size : link.size,
      cookie: '',
      cleanupDirFid: subDir,
    );
  }

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '0',
  }) =>
      _api.listCloudFiles(cookie: _cookie(account), pdirFid: dirFid);

  @override
  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) =>
      _api.getCloudDownloadLink(fid: file.fid, cookie: _cookie(account));

  @override
  Future<void> createFolder({
    required Account account,
    required String parentFid,
    required String name,
  }) =>
      _api.createFolder(
        name: name,
        parentFid: parentFid,
        cookie: _cookie(account),
      );

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) =>
      _api.renameFile(
        fid: file.fid,
        newName: newName,
        cookie: _cookie(account),
      );

  @override
  Future<void> moveFiles({
    required Account account,
    required List<ShareFile> files,
    required String toDirFid,
  }) async {
    await _api.moveFiles(
      fids: [for (final file in files) file.fid],
      toPdirFid: toDirFid,
      cookie: _cookie(account),
    );
  }

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) async {
    await _api.deleteFiles(
      fids: [for (final file in files) file.fid],
      cookie: _cookie(account),
    );
  }

  @override
  Future<ShareInfo> createShare({
    required Account account,
    required List<ShareFile> files,
    required String title,
    required bool withPassword,
    required String passcode,
    required int expiredType,
  }) async {
    final shareId = await _api.createShare(
      fids: [for (final file in files) file.fid],
      title: title,
      urlType: withPassword ? 2 : 1,
      passcode: withPassword ? passcode : '',
      expiredType: expiredType,
      cookie: _cookie(account),
    );
    return _api.getShareInfo(shareId: shareId, cookie: _cookie(account));
  }

  @override
  Future<QuotaInfo?> getQuota({required Account account}) =>
      _api.getQuota(cookie: _cookie(account));

  @override
  void dispose() => _api.dispose();
}
