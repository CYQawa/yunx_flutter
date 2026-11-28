/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../auth/account_repository.dart';
import '../network/baidu_api.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'drive_provider.dart';

/// 百度网盘：匿名分享浏览 + 登录后转存取链 + 个人网盘。
class BaiduDriveProvider extends DriveProvider {
  BaiduDriveProvider({BaiduApi? api}) : _api = api ?? BaiduApi();

  final BaiduApi _api;
  final Map<String, String> _sharePwd = {};
  final Map<String, String> _sekey = {};
  final Map<String, (String shareId, String uk)> _shareInfo = {};

  @override
  SharePlatform get platform => SharePlatform.baidu;

  @override
  bool get supportsGuestBrowse => true;

  /// 百度分享取链必须登录后转存，游客只能浏览列表。
  @override
  bool get supportsGuestDownload => false;

  @override
  bool get supportsCloud => true;

  @override
  bool get supportsUpload => true;

  @override
  bool get supportsShareCreate => true;

  @override
  SharePasscodeMode get sharePasscodeMode => SharePasscodeMode.required;

  @override
  bool get supportsShareSave => true;

  @override
  String get rootFid => '/';

  @override
  String cloudFolderId(ShareFile file) => file.fidToken;

  String _cookie(Account? account) => account?.cookie ?? '';

  String _dir(String fid) => (fid.isEmpty || fid == '0') ? '/' : fid;

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async {
    final code = pwd ?? '';
    _sharePwd[shareId] = code;
    final sekey = code.isEmpty
        ? ''
        : await _api.verifyShare(
            surl: shareId,
            pwd: code,
            cookie: _cookie(account),
          );
    _sekey[shareId] = sekey;
    return ShareSession(shareId: shareId, stoken: sekey, title: '百度网盘分享');
  }

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async {
    final sekey = _sekey[session.shareId] ?? session.stoken;
    final all = <ShareFile>[];
    var page = 1;
    BaiduShareList result;
    do {
      result = await _api.listShare(
        surl: session.shareId,
        sekey: sekey,
        dir: _dir(dirFid),
        cookie: _cookie(account),
        page: page,
      );
      all.addAll(result.files);
      page++;
    } while (result.files.length == BaiduApi.pageSize && page <= 100);
    _shareInfo[session.shareId] = (result.shareId, result.uk);
    return all;
  }

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async {
    if (file.isDir) {
      throw const BaiduApiException('百度分享文件夹请先进入再选择文件下载');
    }
    final cookie = _cookie(account);
    if (cookie.isEmpty) {
      throw const BaiduApiException('百度分享下载需要先登录');
    }
    final info = await _requireShareInfo(session, cookie);
    final dirPath = await _ensureTempDir(cookie);
    final transferred = await _api.transfer(
      shareId: info.$1,
      uk: info.$2,
      sekey: _sekey[session.shareId] ?? session.stoken,
      fsId: file.fid,
      toDir: dirPath,
      cookie: cookie,
    );
    final url = await _api.locateDownload(
      path: transferred.path,
      cookie: cookie,
    );
    // appall 直链不依赖转存文件存活，取链成功即可清理
    try {
      await _api.deleteFile(path: transferred.path, cookie: cookie);
      if (transferred.path.startsWith('/${BaiduApi.tempDirName}/')) {
        await _api.deleteFile(path: '/${BaiduApi.tempDirName}', cookie: cookie);
      }
    } catch (_) {
      // 清理失败不阻断下载
    }
    return DownloadLink(
      fid: transferred.fsId,
      fileName: file.name,
      url: url,
      size: file.size == 0 ? 0 : file.size,
      cookie: '',
    );
  }

  Future<(String, String)> _requireShareInfo(
    ShareSession session,
    String cookie,
  ) async {
    final cached = _shareInfo[session.shareId];
    if (cached != null) return cached;
    final sekey = _sekey[session.shareId] ?? session.stoken;
    final result = await _api.listShare(
      surl: session.shareId,
      sekey: sekey,
      dir: '/',
      cookie: cookie,
    );
    final info = (result.shareId, result.uk);
    _shareInfo[session.shareId] = info;
    return info;
  }

  Future<String> _ensureTempDir(String cookie) async {
    final dir = '/${BaiduApi.tempDirName}';
    try {
      final root = await _api.listCloudFiles(dir: '/', cookie: cookie);
      final exists = root.any((file) => file.isDir && file.fidToken == dir);
      if (exists) return dir;
    } catch (_) {
      // 列表失败仍尝试创建
    }
    try {
      final created = await _api.createDir(path: dir, cookie: cookie);
      if (created != null) return created;
    } catch (_) {
      // 回退根目录
    }
    return '/';
  }

  @override
  Future<void> saveShareFile({
    required Account account,
    required ShareSession session,
    required ShareFile file,
    required String toDirFid,
  }) async {
    final cookie = _cookie(account);
    final info = await _requireShareInfo(session, cookie);
    await _api.transfer(
      shareId: info.$1,
      uk: info.$2,
      sekey: _sekey[session.shareId] ?? session.stoken,
      fsId: file.fid,
      toDir: _dir(toDirFid),
      cookie: cookie,
    );
  }

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '/',
  }) => _api.listCloudFiles(dir: _dir(dirFid), cookie: _cookie(account));

  @override
  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) async {
    final url = await _api.locateDownload(
      path: file.fidToken,
      cookie: _cookie(account),
    );
    return DownloadLink(
      fid: file.fid,
      fileName: file.name,
      url: url,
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
    final parent = _dir(parentFid).replaceAll(RegExp(r'/+$'), '');
    final path = '$parent/$name';
    final created = await _api.createDir(path: path, cookie: _cookie(account));
    if (created == null) throw const BaiduApiException('创建文件夹失败');
  }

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
      throw const UploadException('百度网盘上传需要先登录');
    }
    // 百度 create/precreate 只接受完整路径；面包屑名称就是路径，
    // 根目录的 parentPath 为空列表，必须得到 "/" 而不是 fid。
    final names = [
      for (final name in parentPath)
        if (name.isNotEmpty) name,
    ];
    final parent = '/${names.join('/')}';
    await _api.upload(
      io: io,
      source: source,
      parentPath: parent,
      cookie: cookie,
    );
  }

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) => _api.renameFile(
    path: file.fidToken,
    newName: newName,
    cookie: _cookie(account),
  );

  @override
  Future<void> moveFiles({
    required Account account,
    required List<ShareFile> files,
    required String toDirFid,
  }) => _api.moveFiles(
    paths: [for (final file in files) file.fidToken],
    dest: _dir(toDirFid),
    cookie: _cookie(account),
  );

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) => _api.deleteFiles(
    paths: [for (final file in files) file.fidToken],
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
    final period = switch (expiredType) {
      2 => 1,
      3 => 7,
      4 => 30,
      _ => 0,
    };
    return _api.createShare(
      fsIds: [for (final file in files) file.fid],
      period: period,
      pwd: withPassword ? passcode : '',
      cookie: _cookie(account),
    );
  }

  @override
  Future<QuotaInfo?> getQuota({required Account account}) =>
      _api.getQuota(_cookie(account));

  @override
  void dispose() => _api.dispose();
}
