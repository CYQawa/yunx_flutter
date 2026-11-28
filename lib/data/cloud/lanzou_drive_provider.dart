/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../auth/account_repository.dart';
import '../network/lanzou_api.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'drive_provider.dart';

/// 蓝奏云：HTML 分享页解析/匿名直链 + 个人网盘。
class LanzouDriveProvider extends DriveProvider {
  LanzouDriveProvider({LanzouApi? api}) : _api = api ?? LanzouApi();

  final LanzouApi _api;

  static const _hosts = [
    'https://www.lanzoui.com',
    'https://www.lanzoux.com',
    'https://www.lanzou.com',
    'https://www.lanzn.com',
    'https://www.lanzouj.com',
    'https://www.lanzoue.com',
  ];

  final Map<String, LanzouSharePage> _pages = {};
  final Map<String, String> _passwords = {};
  final Map<String, LanzouLoginParams> _loginParams = {};

  @override
  SharePlatform get platform => SharePlatform.lanzou;

  @override
  bool get supportsGuestBrowse => true;

  @override
  bool get supportsGuestDownload => true;

  @override
  bool get supportsCloud => true;

  @override
  String? get shareSaveUnsupportedReason => '蓝奏分享暂不支持直接转存，请下载后上传';

  @override
  bool get supportsShareCreate => true;

  @override
  bool get supportsUpload => true;

  @override
  String get rootFid => LanzouApi.rootFolderId;

  String _cookie(Account? account) => account?.cookie ?? '';

  String _folderNumeric(String fid) => fid.startsWith(LanzouApi.folderPrefix)
      ? fid.substring(LanzouApi.folderPrefix.length)
      : (fid.isEmpty ? LanzouApi.rootFolderId : fid);

  String _fileNumeric(String fid) => fid.startsWith(LanzouApi.filePrefix)
      ? fid.substring(LanzouApi.filePrefix.length)
      : fid;

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async {
    final password = pwd ?? '';
    Object? lastError;
    for (final host in _hosts) {
      final url = '$host/s/$shareId';
      try {
        final page = await _api.resolveShare(url, password);
        _pages[shareId] = page;
        _passwords[shareId] = password;
        return ShareSession(
          shareId: shareId,
          stoken: password,
          title: page.title,
        );
      } catch (error) {
        lastError = error;
      }
    }
    throw LanzouException(lastError?.toString() ?? '蓝奏分享解析失败，请检查链接是否有效');
  }

  Future<LanzouSharePage> _pageFor(ShareSession session) async {
    final cached = _pages[session.shareId];
    if (cached != null) return cached;
    await createShareSession(
      shareId: session.shareId,
      pwd: _passwords[session.shareId] ?? session.stoken,
    );
    final page = _pages[session.shareId];
    if (page == null) throw const LanzouException('蓝奏分享解析失败');
    return page;
  }

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async {
    final page = await _pageFor(session);
    if (!page.isFolder) {
      final file = page.singleFile;
      return file == null ? const [] : [file];
    }
    return _api.listShareFolder(
      page,
      _passwords[session.shareId] ?? session.stoken,
      dirFid,
    );
  }

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async {
    final page = await _pageFor(session);
    final link = await _api.getShareDownloadLink(
      page,
      file,
      _passwords[session.shareId] ?? session.stoken,
    );
    return DownloadLink(
      fid: file.fid,
      fileName: link.fileName.isEmpty ? file.name : link.fileName,
      url: link.url,
      size: link.size == 0 ? file.size : link.size,
      cookie: '',
    );
  }

  Future<LanzouLoginParams> _params(Account account) async {
    final cached = _loginParams[account.id];
    if (cached != null) return cached;
    final params = await _api.fetchLoginParams(_cookie(account));
    _loginParams[account.id] = params;
    return params;
  }

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '-1',
  }) async {
    final params = await _params(account);
    return _api.listCloudFiles(
      cookie: _cookie(account),
      uid: params.uid,
      vei: params.vei,
      folderId: _folderNumeric(dirFid),
    );
  }

  @override
  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) async {
    final params = await _params(account);
    final link = await _api.getPersonalDownloadLink(
      cookie: _cookie(account),
      uid: params.uid,
      vei: params.vei,
      fileId: _fileNumeric(file.fid),
      fileName: file.name,
    );
    return DownloadLink(
      fid: file.fid,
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
    final params = await _params(account);
    await _api.createFolder(
      cookie: _cookie(account),
      uid: params.uid,
      vei: params.vei,
      parentId: _folderNumeric(parentFid),
      name: name,
    );
  }

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) async {
    final params = await _params(account);
    if (file.isDir) {
      await _api.renameFolder(
        cookie: _cookie(account),
        uid: params.uid,
        vei: params.vei,
        folderId: _folderNumeric(file.fid),
        newName: newName,
      );
    } else {
      await _api.renameFile(
        cookie: _cookie(account),
        uid: params.uid,
        vei: params.vei,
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
    if (files.any((file) => file.isDir)) {
      throw const LanzouException('蓝奏云暂不支持移动文件夹');
    }
    final params = await _params(account);
    for (final file in files) {
      await _api.moveFile(
        cookie: _cookie(account),
        uid: params.uid,
        vei: params.vei,
        folderId: _folderNumeric(toDirFid),
        fileId: _fileNumeric(file.fid),
      );
    }
  }

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) async {
    final params = await _params(account);
    for (final file in files) {
      if (file.isDir) {
        await _api.deleteFolder(
          cookie: _cookie(account),
          uid: params.uid,
          vei: params.vei,
          folderId: _folderNumeric(file.fid),
        );
      } else {
        await _api.deleteFile(
          cookie: _cookie(account),
          uid: params.uid,
          vei: params.vei,
          fileId: _fileNumeric(file.fid),
        );
      }
    }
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
    if (files.length != 1) {
      throw const LanzouException('蓝奏云一次只能分享一个文件或文件夹');
    }
    final params = await _params(account);
    final file = files.single;
    return file.isDir
        ? _api.createFolderShare(
            cookie: _cookie(account),
            uid: params.uid,
            vei: params.vei,
            folderId: _folderNumeric(file.fid),
          )
        : _api.createFileShare(
            cookie: _cookie(account),
            uid: params.uid,
            vei: params.vei,
            fileId: _fileNumeric(file.fid),
          );
  }

  @override
  Future<QuotaInfo?> getQuota({required Account account}) async => null;

  @override
  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) async {
    final params = await _params(account);
    await _api.upload(
      io: io,
      file: source,
      parentFolderId: _folderNumeric(parentFid),
      cookie: _cookie(account),
      uid: params.uid,
      vei: params.vei,
    );
  }

  @override
  void dispose() {}
}
