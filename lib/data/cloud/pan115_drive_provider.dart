/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../auth/account_repository.dart';
import '../network/pan115_api.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'drive_provider.dart';

/// 115 网盘：游客/登录分享列表与直链 + 个人网盘 + 电脑端 RSA 下载协议。
class Pan115DriveProvider extends DriveProvider {
  Pan115DriveProvider({Pan115Api? api}) : _api = api ?? Pan115Api();

  final Pan115Api _api;
  final Map<String, String> _receives = {};
  final Map<String, String> _userIds = {};
  final Map<String, String> _titles = {};

  @override
  SharePlatform get platform => SharePlatform.pan115;

  @override
  bool get supportsGuestBrowse => true;

  @override
  bool get supportsGuestDownload => true;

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
  List<ShareExpireOption> get shareExpireOptions => const [
    ShareExpireOption('长期', 101),
    ShareExpireOption('1 天', 102),
    ShareExpireOption('3 天', 103),
    ShareExpireOption('7 天', 104),
    ShareExpireOption('15 天', 105),
  ];

  String _cookie(Account? account) => account?.cookie ?? '';

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async {
    final receive = pwd ?? '';
    _receives[shareId] = receive;
    final page = await _api.getSharePage(
      shareCode: shareId,
      receiveCode: receive,
      cid: '0',
      cookie: _cookie(account),
    );
    _userIds[shareId] = page.userId;
    _titles[shareId] = page.title;
    return ShareSession(
      shareId: shareId,
      stoken: page.userId,
      title: page.title.isEmpty ? '115 网盘分享' : page.title,
    );
  }

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async {
    final receive = _receives[session.shareId] ?? '';
    final cookie = _cookie(account);
    final all = <ShareFile>[];
    var offset = 0;
    while (true) {
      final page = await _api.getSharePage(
        shareCode: session.shareId,
        receiveCode: receive,
        cid: dirFid.isEmpty ? '0' : dirFid,
        cookie: cookie,
        offset: offset,
      );
      _userIds[session.shareId] = page.userId;
      _titles[session.shareId] = page.title;
      all.addAll(page.files);
      offset += page.files.length;
      if (page.files.isEmpty ||
          page.files.length < 100 ||
          (page.total > 0 && all.length >= page.total)) {
        break;
      }
    }
    return all;
  }

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async {
    if (file.isDir) {
      throw const Pan115Exception('115 分享文件夹请先进入再选择文件下载');
    }
    var userId = _userIds[session.shareId] ?? '';
    if (userId.isEmpty) {
      final page = await _api.getSharePage(
        shareCode: session.shareId,
        receiveCode: _receives[session.shareId] ?? '',
        cid: '0',
        cookie: _cookie(account),
      );
      userId = page.userId;
      _userIds[session.shareId] = userId;
    }
    return _api.getShareDownloadLink(
      shareCode: session.shareId,
      receiveCode: _receives[session.shareId] ?? '',
      userId: userId,
      file: file,
      cookie: _cookie(account),
    );
  }

  @override
  Future<void> saveShareFile({
    required Account account,
    required ShareSession session,
    required ShareFile file,
    required String toDirFid,
  }) => _api.receiveShare(
    shareCode: session.shareId,
    receiveCode: _receives[session.shareId] ?? '',
    fileId: file.fid,
    toCid: toDirFid.isEmpty ? '0' : toDirFid,
    cookie: _cookie(account),
  );

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '0',
  }) => _api.listFiles(
    cid: dirFid.isEmpty ? '0' : dirFid,
    cookie: _cookie(account),
  );

  @override
  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) => _api.getDownloadLink(file: file, cookie: _cookie(account));

  @override
  Future<void> createFolder({
    required Account account,
    required String parentFid,
    required String name,
  }) async {
    await _api.createDir(
      pid: parentFid.isEmpty ? '0' : parentFid,
      name: name,
      cookie: _cookie(account),
    );
  }

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) => _api.rename(id: file.fid, newName: newName, cookie: _cookie(account));

  @override
  Future<void> moveFiles({
    required Account account,
    required List<ShareFile> files,
    required String toDirFid,
  }) => _api.move(
    fids: [for (final file in files) file.fid],
    toPid: toDirFid.isEmpty ? '0' : toDirFid,
    cookie: _cookie(account),
  );

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) => _api.delete(
    fids: [for (final file in files) file.fid],
    pid: files.isEmpty
        ? '0'
        : (files.first.parentFid.isEmpty ? '0' : files.first.parentFid),
    cookie: _cookie(account),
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
    final duration = switch (expiredType) {
      102 => '1',
      103 => '3',
      104 => '7',
      105 => '15',
      _ => '-1',
    };
    return _api.createShare(
      fileIds: [for (final file in files) file.fid],
      duration: duration,
      cookie: _cookie(account),
    );
  }

  @override
  Future<QuotaInfo?> getQuota({required Account account}) =>
      _api.getQuota(cookie: _cookie(account));

  @override
  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) async {
    final cookie = _cookie(account);
    if (cookie.isEmpty) {
      throw const Pan115Exception('请先登录115网盘');
    }
    await _api.upload(
      io: io,
      pid: parentFid.isEmpty ? rootFid : parentFid,
      cookie: cookie,
    );
  }

  @override
  void dispose() => _api.dispose();
}
