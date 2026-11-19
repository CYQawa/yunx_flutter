/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../auth/account_repository.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import '../network/uc_api.dart';
import 'drive_provider.dart';

/// UC 网盘：游客/登录分享直链 + 个人网盘（与夸克同构，视频用 preview 取原画）。
class UCDriveProvider extends DriveProvider {
  UCDriveProvider({UCApi? api}) : _api = api ?? UCApi();

  final UCApi _api;

  static const _videoExts = {
    'mp4', 'mkv', 'mov', 'avi', 'webm', 'flv', 'ts', 'm3u8', 'wmv', 'rmvb',
  };

  @override
  SharePlatform get platform => SharePlatform.uc;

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
      _api.listShareFiles(
        shareId: session.shareId,
        stoken: session.stoken,
        dirFid: dirFid,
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
      return _api.getGuestShareDownloadLink(
        fid: file.fid,
        fidToken: file.fidToken,
        stoken: session.stoken,
        pwdId: session.shareId,
      );
    }
    if (_isVideo(file.name)) {
      final preview = await _api.getVideoPreview(
        pwdId: session.shareId,
        stoken: session.stoken,
        fid: file.fid,
        fidToken: file.fidToken,
        cookie: cookie,
      );
      if (preview != null) {
        return DownloadLink(
          fid: preview.fid,
          fileName: file.name,
          url: preview.url,
          size: preview.size == 0 ? file.size : preview.size,
          cookie: '',
        );
      }
    }
    final link = await _api.getShareDownloadLink(
      fid: file.fid,
      fidToken: file.fidToken,
      stoken: session.stoken,
      pwdId: session.shareId,
      cookie: cookie,
    );
    return DownloadLink(
      fid: link.fid,
      fileName: link.fileName.isEmpty ? file.name : link.fileName,
      url: link.url,
      size: link.size == 0 ? file.size : link.size,
      cookie: '',
    );
  }

  bool _isVideo(String name) {
    final index = name.lastIndexOf('.');
    if (index < 0 || index == name.length - 1) return false;
    return _videoExts.contains(name.substring(index + 1).toLowerCase());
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
