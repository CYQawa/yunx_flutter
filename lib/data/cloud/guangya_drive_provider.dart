/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:math';

import '../auth/account_repository.dart';
import '../network/guangya_api.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'drive_provider.dart';

/// 光鸭云盘：分享摘要/提取码令牌/游标翻页/分享直链 + 个人盘。
class GuangYaDriveProvider extends DriveProvider {
  GuangYaDriveProvider({GuangYaApi? api}) : _api = api ?? GuangYaApi();

  final GuangYaApi _api;
  final Random _random = Random();

  /// shareId → 提取码：列目录/取链时会重取分享令牌，必须沿用同一份提取码。
  final Map<String, String> _sharePwd = {};

  @override
  SharePlatform get platform => SharePlatform.guangya;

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

  @override
  String get rootFid => '';

  String _token(Account? account) => account?.credential['accessToken'] ?? '';

  void _useDevice(Account? account) {
    _api.businessDeviceId = account?.credential['deviceId'];
  }

  Future<String> _freshShareToken(ShareSession session) async {
    final pwd = _sharePwd[session.shareId] ?? '';
    try {
      return await _api.getShareAccessToken(session.shareId, pwd);
    } catch (_) {
      return session.stoken;
    }
  }

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async {
    _useDevice(account);
    final code = pwd ?? '';
    _sharePwd[shareId] = code;
    final token = await _api.getShareAccessToken(shareId, code);
    final title = await _api.getShareSummary(shareId) ?? '光鸭分享';
    return ShareSession(shareId: shareId, stoken: token, title: title);
  }

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async {
    _useDevice(account);
    final token = await _freshShareToken(session);
    final all = <ShareFile>[];
    final seen = <String>{};
    String? cursor;
    var pages = 0;
    do {
      final (files, next) = await _api.listShareFiles(
        accessToken: token,
        parentId: dirFid.isEmpty ? '' : dirFid,
        cursor: cursor,
      );
      for (final file in files) {
        if (seen.add(file.fid)) all.add(file);
      }
      cursor = next;
      pages++;
    } while (cursor != null && pages < 1000);
    return all;
  }

  @override
  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  }) async {
    _useDevice(account);
    final token = await _freshShareToken(session);
    try {
      return await _api.getShareDownloadUrl(file: file, accessToken: token);
    } on GuangYaShareRestrictedException {
      final accountToken = _token(account);
      if (accountToken.isEmpty) {
        throw const GuangYaException('分享者未开启免登录下载，请先在网盘页登录光鸭');
      }
      return _transferAndDownload(session, file, accountToken);
    }
  }

  Future<DownloadLink> _transferAndDownload(
    ShareSession session,
    ShareFile file,
    String accountToken,
  ) async {
    final folderName =
        'AsterLink临时转存_${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(999999)}';
    final folderId = await _api.createDir(
      accessToken: accountToken,
      parentId: '',
      name: folderName,
    );
    try {
      final shareToken = await _freshShareToken(session);
      await _api.restoreShare(
        accountToken: accountToken,
        shareToken: shareToken,
        files: [file],
        parentId: folderId,
      );
      final target = await _pollCopiedFile(accountToken, folderId, file);
      final link = await _api.getDownloadLink(
        accessToken: accountToken,
        file: target,
      );
      return DownloadLink(
        fid: target.fid,
        fileName: file.name,
        url: link.url,
        size: link.size == 0 ? file.size : link.size,
        cookie: '',
        cleanupDirFid: folderId,
      );
    } catch (_) {
      try {
        await _api.deleteFiles(
          accessToken: accountToken,
          files: [
            ShareFile(
              fid: folderId,
              name: folderName,
              size: 0,
              isDir: true,
              fidToken: '',
              updatedAt: '',
            ),
          ],
        );
      } catch (_) {
        // 清理失败不覆盖原始错误
      }
      rethrow;
    }
  }

  Future<ShareFile> _pollCopiedFile(
    String token,
    String folderId,
    ShareFile source,
  ) async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 750));
      List<ShareFile> files;
      try {
        files = await _api.listCloudFiles(
          accessToken: token,
          parentId: folderId,
        );
      } catch (_) {
        continue;
      }
      final matches = [
        for (final file in files)
          if (!file.isDir && file.name == source.name) file,
      ];
      if (matches.length > 1) {
        throw const GuangYaException('转存目录出现同名文件，无法确认目标');
      }
      final target = matches.isEmpty ? null : matches.first;
      if (target != null) {
        if (source.size > 0 && target.size > 0 && source.size != target.size) {
          throw const GuangYaException('转存文件大小不一致');
        }
        return target;
      }
    }
    throw const GuangYaException('转存超时，目标文件未出现');
  }

  @override
  Future<void> saveShareFile({
    required Account account,
    required ShareSession session,
    required ShareFile file,
    required String toDirFid,
  }) async {
    _useDevice(account);
    final shareToken = await _freshShareToken(session);
    await _api.restoreShare(
      accountToken: _token(account),
      shareToken: shareToken,
      files: [file],
      parentId: toDirFid,
    );
  }

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '',
  }) {
    _useDevice(account);
    return _api.listCloudFiles(accessToken: _token(account), parentId: dirFid);
  }

  @override
  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) {
    _useDevice(account);
    return _api.getDownloadLink(accessToken: _token(account), file: file);
  }

  @override
  Future<void> createFolder({
    required Account account,
    required String parentFid,
    required String name,
  }) async {
    _useDevice(account);
    await _api.createDir(
      accessToken: _token(account),
      parentId: parentFid,
      name: name,
    );
  }

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) {
    _useDevice(account);
    return _api.renameFile(
      accessToken: _token(account),
      file: file,
      newName: newName,
    );
  }

  @override
  Future<void> moveFiles({
    required Account account,
    required List<ShareFile> files,
    required String toDirFid,
  }) {
    _useDevice(account);
    return _api.moveFiles(
      accessToken: _token(account),
      files: files,
      toParentId: toDirFid,
    );
  }

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) {
    _useDevice(account);
    return _api.deleteFiles(accessToken: _token(account), files: files);
  }

  @override
  Future<ShareInfo> createShare({
    required Account account,
    required List<ShareFile> files,
    required String title,
    required bool withPassword,
    required String passcode,
    required int expiredType,
  }) {
    _useDevice(account);
    final days = switch (expiredType) {
      2 => 1,
      3 => 7,
      4 => 30,
      _ => 0,
    };
    return _api.createShare(
      accessToken: _token(account),
      files: files,
      title: title,
      passcode: withPassword ? passcode : '',
      expireDays: days,
    );
  }

  @override
  Future<QuotaInfo?> getQuota({required Account account}) {
    _useDevice(account);
    return _api.getQuota(accessToken: _token(account));
  }

  @override
  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) async {
    _useDevice(account);
    await _api.upload(
      io: io,
      file: source,
      parentId: parentFid,
      accessToken: _token(account),
    );
  }

  @override
  void dispose() => _api.dispose();
}
