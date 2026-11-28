/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../auth/account_repository.dart';
import '../network/ilanzou_api.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'drive_provider.dart';

/// 蓝奏云优享版：分享列表/匿名直链 + 个人盘（分享创建原版就不支持）。
class ILanzouDriveProvider extends DriveProvider {
  ILanzouDriveProvider({ILanzouApi? api}) : _api = api ?? ILanzouApi();

  final ILanzouApi _api;
  final Map<String, String> _uuids = {};

  @override
  SharePlatform get platform => SharePlatform.ilanzou;

  @override
  bool get supportsGuestBrowse => true;

  @override
  bool get supportsGuestDownload => true;

  @override
  bool get supportsCloud => true;

  @override
  bool get supportsShareCreate => false;

  @override
  bool get supportsShareSave => true;

  @override
  bool get supportsUpload => true;

  String _token(Account? account) => account?.credential['appToken'] ?? '';

  Future<String> _uuid(Account? account) async {
    final existing = account?.credential['uuid'] ?? '';
    if (existing.isNotEmpty) return existing;
    final cached = _uuids[account?.id ?? ''];
    if (cached != null) return cached;
    final value = await _api.getUuid();
    _uuids[account?.id ?? ''] = value;
    return value;
  }

  String _userId(Account? account) => account?.credential['userId'] ?? '';

  String _folderNumeric(String fid) =>
      fid.startsWith('d:') ? fid.substring(2) : (fid == '0' ? '0' : fid);

  String _fileNumeric(String fid) =>
      fid.startsWith('f:') ? fid.substring(2) : fid;

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async => ShareSession(shareId: shareId, stoken: shareId, title: '蓝奏云优享分享');

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async {
    final uuid = await _uuid(account);
    return _api.shareList(
      shareId: session.stoken,
      folderId: (dirFid.isEmpty || dirFid == '0')
          ? null
          : _folderNumeric(dirFid),
      uuid: uuid,
    );
  }

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async {
    if (file.isDir) {
      throw const ILanzouException('文件夹请先进入再选择文件下载');
    }
    final uuid = await _uuid(account);
    final link = await _api.shareDownload(
      shareId: session.stoken,
      fileId: _fileNumeric(file.fid),
      userId: _userId(account),
      uuid: uuid,
    );
    return DownloadLink(
      fid: file.fid,
      fileName: file.name,
      url: link.url,
      size: file.size,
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
    final uuid = await _uuid(account);
    final key = await _api.transferShare(
      appToken: _token(account),
      uuid: uuid,
      shareId: session.stoken,
      fileIds: file.isDir ? const [] : [_fileNumeric(file.fid)],
      folderIds: file.isDir ? [_folderNumeric(file.fid)] : const [],
      targetFolderId: toDirFid.isEmpty ? '0' : _folderNumeric(toDirFid),
    );
    if (key.isNotEmpty) {
      for (var i = 0; i < 30; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final count = await _api.transferCount(
          appToken: _token(account),
          uuid: uuid,
          transferKey: key,
        );
        if (count == 1) return;
      }
      throw const ILanzouException('转存处理中，请稍后刷新网盘');
    }
  }

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '0',
  }) async {
    final uuid = await _uuid(account);
    return _api.listFiles(
      appToken: _token(account),
      uuid: uuid,
      folderId: dirFid.isEmpty ? '0' : _folderNumeric(dirFid),
    );
  }

  @override
  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) async {
    final uuid = await _uuid(account);
    final link = await _api.getDownloadLink(
      appToken: _token(account),
      uuid: uuid,
      fileId: _fileNumeric(file.fid),
      userId: _userId(account),
    );
    return DownloadLink(
      fid: file.fid,
      fileName: file.name,
      url: link.url,
      size: file.size,
      cookie: '',
    );
  }

  @override
  Future<void> createFolder({
    required Account account,
    required String parentFid,
    required String name,
  }) async {
    final uuid = await _uuid(account);
    await _api.createDir(
      appToken: _token(account),
      uuid: uuid,
      parentId: parentFid.isEmpty ? '0' : _folderNumeric(parentFid),
      name: name,
    );
  }

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) async {
    final uuid = await _uuid(account);
    if (file.isDir) {
      await _api.renameFolder(
        appToken: _token(account),
        uuid: uuid,
        folderId: _folderNumeric(file.fid),
        newName: newName,
      );
    } else {
      await _api.renameFile(
        appToken: _token(account),
        uuid: uuid,
        fileId: _fileNumeric(file.fid),
        newName: newName,
      );
    }
  }

  @override
  Future<void> moveFiles({
    required Account account,
    required List<ShareFile> files,
    required String toDirFid,
  }) async {
    final uuid = await _uuid(account);
    await _api.moveEntries(
      appToken: _token(account),
      uuid: uuid,
      folderIds: [
        for (final file in files)
          if (file.isDir) _folderNumeric(file.fid),
      ],
      fileIds: [
        for (final file in files)
          if (!file.isDir) _fileNumeric(file.fid),
      ],
      targetId: toDirFid.isEmpty ? '0' : _folderNumeric(toDirFid),
    );
  }

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) async {
    final uuid = await _uuid(account);
    await _api.deleteEntries(
      appToken: _token(account),
      uuid: uuid,
      folderIds: [
        for (final file in files)
          if (file.isDir) _folderNumeric(file.fid),
      ],
      fileIds: [
        for (final file in files)
          if (!file.isDir) _fileNumeric(file.fid),
      ],
    );
  }

  @override
  Future<QuotaInfo?> getQuota({required Account account}) async {
    final uuid = await _uuid(account);
    return _api.getQuota(appToken: _token(account), uuid: uuid);
  }

  @override
  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) async {
    final uuid = await _uuid(account);
    await _api.upload(
      io: io,
      file: source,
      folderId: parentFid.isEmpty ? '0' : _folderNumeric(parentFid),
      appToken: _token(account),
      uuid: uuid,
    );
  }

  @override
  void dispose() => _api.dispose();
}
