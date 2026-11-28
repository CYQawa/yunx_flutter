/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../auth/account_repository.dart';
import '../network/credential_text.dart';
import '../network/pan123_api.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'drive_provider.dart';

/// 123 云盘：匿名分享列表 + 登录后签名取链 + 个人网盘。
class Pan123DriveProvider extends DriveProvider {
  Pan123DriveProvider({Pan123Api? api}) : _api = api ?? Pan123Api();

  final Pan123Api _api;
  final Map<String, String> _sharePwd = {};

  @override
  SharePlatform get platform => SharePlatform.pan123;

  @override
  bool get supportsGuestBrowse => true;

  /// 123 的分享取链接口必须登录 + 签名，游客只能浏览列表。
  @override
  bool get supportsGuestDownload => false;

  @override
  bool get supportsCloud => true;

  @override
  bool get supportsUpload => true;

  @override
  bool get supportsShareCreate => true;

  @override
  bool get supportsShareSave => true;

  String _token(Account? account) =>
      normalizeCredentialValue(account?.credential['accessToken'] ?? '');

  String _folderId(String fid) {
    if (fid.isEmpty || fid == '0') return '0';
    return fid;
  }

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async {
    _sharePwd[shareId] = pwd ?? '';
    return ShareSession(shareId: shareId, stoken: shareId, title: '123 云盘分享');
  }

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async {
    final all = <ShareFile>[];
    var next = '0';
    var page = 1;
    while (page <= 200) {
      final (files, cursor) = await _api.getShareFiles(
        shareKey: session.stoken,
        sharePwd: _sharePwd[session.shareId] ?? '',
        parentFileId: _folderId(dirFid),
        next: next,
        page: page,
      );
      all.addAll(files);
      if (cursor == null) break;
      next = cursor;
      page++;
    }
    return all;
  }

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async {
    final token = _token(account);
    if (token.isEmpty) {
      throw const Pan123Exception('123 云盘分享下载需要先登录');
    }
    return _api.getShareDownloadLink(
      shareKey: session.stoken,
      file: file,
      token: token,
    );
  }

  @override
  Future<void> saveShareFile({
    required Account account,
    required ShareSession session,
    required ShareFile file,
    required String toDirFid,
  }) async {
    final (taskId, shareId) = await _api.copySave(
      shareKey: session.shareId,
      sharePwd: _sharePwd[session.shareId] ?? '',
      file: file,
      toDirFid: toDirFid.isEmpty ? '0' : toDirFid,
      token: _token(account),
    );
    await _api.pollCopySave(
      taskId: taskId,
      shareId: shareId,
      token: _token(account),
    );
  }

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '0',
  }) => _api.listCloudFiles(
    parentFileId: _folderId(dirFid),
    token: _token(account),
  );

  @override
  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) => _api.getDownloadLink(file: file, token: _token(account));

  @override
  Future<void> createFolder({
    required Account account,
    required String parentFid,
    required String name,
  }) async {
    await _api.createDir(
      parentFileId: _folderId(parentFid),
      name: name,
      token: _token(account),
    );
  }

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) => _api.renameFile(file: file, newName: newName, token: _token(account));

  @override
  Future<void> moveFiles({
    required Account account,
    required List<ShareFile> files,
    required String toDirFid,
  }) => _api.moveFiles(
    files: files,
    toParentFileId: _folderId(toDirFid),
    token: _token(account),
  );

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) => _api.deleteFiles(files: files, token: _token(account));

  @override
  Future<ShareInfo> createShare({
    required Account account,
    required List<ShareFile> files,
    required String title,
    required bool withPassword,
    required String passcode,
    required int expiredType,
  }) {
    final days = switch (expiredType) {
      2 => 1,
      3 => 7,
      4 => 30,
      _ => null,
    };
    return _api.createShare(
      files: files,
      shareName: title,
      expiration: _expiration(days),
      sharePwd: withPassword ? passcode : '',
      token: _token(account),
    );
  }

  String _expiration(int? days) {
    if (days == null) return Pan123Api.expirationForever;
    // 123 要绝对时间 +08:00；用固定 +08 时区格式化，避免跟随设备时区。
    final shanghai = DateTime.now()
        .toUtc()
        .add(const Duration(hours: 8))
        .add(Duration(days: days));
    String two(int v) => v.toString().padLeft(2, '0');
    return '${shanghai.year}-${two(shanghai.month)}-${two(shanghai.day)}'
        'T${two(shanghai.hour)}:${two(shanghai.minute)}:${two(shanghai.second)}+08:00';
  }

  @override
  Future<QuotaInfo?> getQuota({required Account account}) =>
      _api.getQuota(token: _token(account));

  @override
  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) async {
    final token = _token(account);
    if (token.isEmpty) {
      throw const Pan123Exception('请先登录 123 云盘');
    }
    await _api.upload(io: io, parentFileId: _folderId(parentFid), token: token);
  }

  @override
  void dispose() => _api.dispose();
}
