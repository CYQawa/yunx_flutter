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
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'drive_provider.dart';

/// UC 网盘：游客/登录分享直链 + 个人网盘（与夸克同构，视频用 preview 取原画）。
class UCDriveProvider extends DriveProvider {
  UCDriveProvider({UCApi? api, this.repository}) : _api = api ?? UCApi();

  final UCApi _api;
  final AccountRepository? repository;

  static const _refreshInterval = Duration(minutes: 90);
  final Map<String, String> _cookies = {};
  final Map<String, DateTime> _lastRefresh = {};

  static const _videoExts = {
    'mp4',
    'mkv',
    'mov',
    'avi',
    'webm',
    'flv',
    'ts',
    'm3u8',
    'wmv',
    'rmvb',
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

  @override
  bool get supportsShareSave => true;

  @override
  bool get supportsUpload => true;

  String _rawCookie(Account? account) {
    if (account == null) return '';
    return _cookies[account.id] ?? account.cookie ?? '';
  }

  Future<String> _cookieFor(Account? account) async {
    final current = _rawCookie(account);
    if (account == null || current.isEmpty) return current;
    final last = _lastRefresh[account.id];
    if (last != null && DateTime.now().difference(last) < _refreshInterval) {
      return current;
    }
    final refreshed = await _api.refreshSession(cookie: current);
    _lastRefresh[account.id] = DateTime.now();
    if (refreshed == null || refreshed == current) return current;
    _cookies[account.id] = refreshed;
    await repository?.updateCredential(
      account.id,
      (credential) => {...credential, 'cookie': refreshed},
    );
    return refreshed;
  }

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async =>
      _api.getShareToken(shareId, pwd, cookie: await _cookieFor(account));

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async => _api.listShareFiles(
    shareId: session.shareId,
    stoken: session.stoken,
    dirFid: dirFid,
    cookie: await _cookieFor(account),
  );

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async {
    final cookie = await _cookieFor(account);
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
  Future<void> saveShareFile({
    required Account account,
    required ShareSession session,
    required ShareFile file,
    required String toDirFid,
  }) async {
    final cookie = await _cookieFor(account);
    final taskId = await _api.saveShareFile(
      shareId: session.shareId,
      stoken: session.stoken,
      pdirFid: file.parentFid,
      fid: file.fid,
      fidToken: file.fidToken,
      toPdirFid: toDirFid,
      cookie: cookie,
    );
    await _api.pollTask(taskId: taskId, cookie: cookie);
  }

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '0',
  }) async =>
      _api.listCloudFiles(cookie: await _cookieFor(account), pdirFid: dirFid);

  @override
  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) async {
    final cookie = await _cookieFor(account);
    // 视频不能直接取个人云盘直链：非会员会被替换成 UC 的 VIP 宣传片。
    // 与 Kotlin 版一致，先走「创建分享 → 分享解析 → video_preview 原画」，
    // 再回退转码播放流，最后才是普通文件直链。
    if (_isVideo(file.name)) {
      final viaShare = await _videoCloudLinkViaShare(file, cookie);
      if (viaShare != null) return viaShare;
      final play = await _api.getPlayLink(fid: file.fid, cookie: cookie);
      if (play != null) {
        return DownloadLink(
          fid: file.fid,
          fileName: file.name,
          url: play.url,
          size: 0,
          cookie: '',
          isHls: play.isHls,
        );
      }
    }
    try {
      return await _api.getDownloadLink(fid: file.fid, cookie: cookie);
    } catch (_) {
      return _api.getCloudDownloadLink(fid: file.fid, cookie: cookie);
    }
  }

  Future<DownloadLink?> _videoCloudLinkViaShare(
    ShareFile file,
    String cookie,
  ) async {
    try {
      final shareId = await _api.createShare(
        fids: [file.fid],
        title: file.name,
        urlType: 1,
        passcode: '',
        // UC 的 2 等于 1 天有效期。
        expiredType: 2,
        cookie: cookie,
      );
      final info = await _api.getShareInfo(shareId: shareId, cookie: cookie);
      final pwdId = info.pwdId.trim().isEmpty ? shareId : info.pwdId;
      final session = await _api.getShareToken(pwdId, null, cookie: cookie);
      final files = await _api.listShareFiles(
        shareId: pwdId,
        stoken: session.stoken,
        dirFid: '0',
        cookie: cookie,
      );
      if (files.isEmpty) return null;
      final target = files.firstWhere(
        (item) => item.fid == file.fid,
        orElse: () => files.first,
      );
      final preview = await _api.getVideoPreview(
        pwdId: pwdId,
        stoken: session.stoken,
        fid: target.fid,
        fidToken: target.fidToken,
        cookie: cookie,
      );
      if (preview == null) return null;
      return DownloadLink(
        fid: preview.fid,
        fileName: file.name,
        url: preview.url,
        size: preview.size == 0 ? file.size : preview.size,
        cookie: '',
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> createFolder({
    required Account account,
    required String parentFid,
    required String name,
  }) async => _api.createFolder(
    name: name,
    parentFid: parentFid,
    cookie: await _cookieFor(account),
  );

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) async => _api.renameFile(
    fid: file.fid,
    newName: newName,
    cookie: await _cookieFor(account),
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
      cookie: await _cookieFor(account),
    );
  }

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) async {
    await _api.deleteFiles(
      fids: [for (final file in files) file.fid],
      cookie: await _cookieFor(account),
    );
  }

  @override
  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) async {
    await _api.upload(
      io: io,
      source: source,
      parentFid: parentFid,
      cookie: await _cookieFor(account),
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
    final cookie = await _cookieFor(account);
    final shareId = await _api.createShare(
      fids: [for (final file in files) file.fid],
      title: title,
      urlType: withPassword ? 2 : 1,
      passcode: withPassword ? passcode : '',
      expiredType: expiredType,
      cookie: cookie,
    );
    return _api.getShareInfo(shareId: shareId, cookie: cookie);
  }

  @override
  Future<QuotaInfo?> getQuota({required Account account}) async =>
      _api.getQuota(cookie: await _cookieFor(account));

  @override
  void dispose() => _api.dispose();
}
