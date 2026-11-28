/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../auth/account_repository.dart';
import '../auth/xunlei_token_service.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import '../network/xunlei_api.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'drive_provider.dart';

class _XunleiCreds {
  const _XunleiCreds({
    required this.account,
    required this.accessToken,
    required this.deviceId,
    required this.captchaToken,
    required this.userId,
  });

  final Account account;
  final String accessToken;
  final String deviceId;
  final String captchaToken;
  final String userId;
}

/// 迅雷网盘：匿名分享浏览 + 登录/游客分享列表 + 登录转存取链 + 个人网盘。
class XunleiDriveProvider extends DriveProvider {
  XunleiDriveProvider({
    XunleiApi? api,
    this.repository,
    XunleiTokenService? tokenService,
  }) : _api = api ?? XunleiApi(),
       _tokenService =
           tokenService ??
           (repository == null ? null : XunleiTokenService(repository));

  final XunleiApi _api;
  final AccountRepository? repository;
  final XunleiTokenService? _tokenService;

  final Map<String, String> _passCodes = {};
  final Map<String, String> _passCodeTokens = {};
  final Map<String, String> _captchas = {};
  final String _guestDeviceId = XunleiApi.newDeviceId();

  @override
  SharePlatform get platform => SharePlatform.xunlei;

  @override
  bool get supportsGuestBrowse => true;

  /// 分享取链必须先转存到个人网盘，游客只能浏览。
  @override
  bool get supportsGuestDownload => false;

  @override
  bool get supportsCloud => true;

  @override
  bool get supportsUpload => true;

  @override
  bool get supportsShareCreate => true;

  @override
  SharePasscodeMode get sharePasscodeMode => SharePasscodeMode.requiredOrAuto;

  @override
  bool get supportsShareSave => true;

  @override
  String get rootFid => '';

  String _deviceId(Account? account) =>
      account?.credential['deviceId'] ?? _guestDeviceId;

  Future<_XunleiCreds> _creds(Account account) async {
    var current = account;
    final tokens = _tokenService;
    if (tokens != null) {
      current = await tokens.ensureFresh(current);
    }
    final access = current.credential['accessToken'] ?? '';
    final captcha =
        _captchas[current.id] ?? current.credential['captchaToken'] ?? '';
    final userId = current.credential['userId'] ?? XunleiApi.jwtSub(access);
    return _XunleiCreds(
      account: current,
      accessToken: access,
      deviceId: _deviceId(current),
      captchaToken: captcha,
      userId: userId,
    );
  }

  Future<T> _withAuth<T>(
    Account? account,
    Future<T> Function(_XunleiCreds creds) call,
  ) async {
    if (account == null) {
      return call(
        _XunleiCreds(
          account: Account(
            id: '',
            platform: 'xunlei',
            nickname: '',
            remark: '',
            isPrimary: false,
            kind: CredentialKind.token,
            credential: const {},
            status: AccountStatus.active,
            updatedAt: DateTime.now(),
          ),
          accessToken: '',
          deviceId: _guestDeviceId,
          captchaToken: '',
          userId: '',
        ),
      );
    }
    var creds = await _creds(account);
    try {
      return await call(creds);
    } on XunleiUnauthorizedException {
      if (_tokenService == null) rethrow;
      final refreshed = await _tokenService.forceRefresh(creds.account);
      creds = _XunleiCreds(
        account: refreshed,
        accessToken: refreshed.credential['accessToken'] ?? '',
        deviceId: _deviceId(refreshed),
        captchaToken:
            _captchas[refreshed.id] ??
            refreshed.credential['captchaToken'] ??
            '',
        userId:
            refreshed.credential['userId'] ??
            XunleiApi.jwtSub(refreshed.credential['accessToken'] ?? ''),
      );
      return call(creds);
    } finally {
      await _persistCaptcha(creds);
    }
  }

  Future<void> _persistCaptcha(_XunleiCreds creds) async {
    final latest = _api.lastCaptchaToken;
    if (latest.isEmpty) return;
    _captchas[creds.account.id] = latest;
    if (creds.captchaToken == latest) return;
    final repo = repository;
    if (repo == null || creds.account.id.isEmpty) return;
    await repo.updateCredential(
      creds.account.id,
      (credential) => {...credential, 'captchaToken': latest},
    );
  }

  @override
  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  }) async {
    _passCodes[shareId] = pwd ?? '';
    return ShareSession(shareId: shareId, stoken: shareId, title: '迅雷网盘分享');
  }

  @override
  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  }) async {
    final passCode = _passCodes[session.shareId] ?? '';
    final all = <ShareFile>[];
    if (dirFid.isEmpty || dirFid == '0') {
      var token = '';
      for (var page = 0; page < 100; page++) {
        final result = await _withAuth(
          account,
          (creds) => _api.getShare(
            shareId: session.shareId,
            passCode: passCode,
            accessToken: creds.accessToken,
            deviceId: creds.deviceId,
            captchaToken: creds.captchaToken,
            userId: creds.userId,
            pageToken: token,
          ),
        );
        _passCodeTokens[session.shareId] = result.passCodeToken;
        all.addAll(result.files);
        token = result.nextPageToken;
        if (token.isEmpty) break;
      }
      return all;
    }
    var token = _passCodeTokens[session.shareId] ?? '';
    if (token.isEmpty) {
      final root = await _withAuth(
        account,
        (creds) => _api.getShare(
          shareId: session.shareId,
          passCode: passCode,
          accessToken: creds.accessToken,
          deviceId: creds.deviceId,
          captchaToken: creds.captchaToken,
          userId: creds.userId,
        ),
      );
      token = root.passCodeToken;
      _passCodeTokens[session.shareId] = token;
    }
    var pageToken = '';
    for (var page = 0; page < 100; page++) {
      final (files, next) = await _withAuth(
        account,
        (creds) => _api.getShareDetail(
          shareId: session.shareId,
          parentId: dirFid,
          passCodeToken: token,
          accessToken: creds.accessToken,
          deviceId: creds.deviceId,
          captchaToken: creds.captchaToken,
          userId: creds.userId,
          pageToken: pageToken,
        ),
      );
      all.addAll(files);
      pageToken = next;
      if (pageToken.isEmpty) break;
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
      throw const XunleiException('迅雷分享下载需要先登录');
    }
    if (file.isDir) {
      throw const XunleiException('迅雷分享文件夹请先进入再选择文件下载');
    }
    return _withAuth(account, (creds) async {
      final tempDir = await _api.ensureTempDir(
        accessToken: creds.accessToken,
        deviceId: creds.deviceId,
        captchaToken: creds.captchaToken,
        userId: creds.userId,
      );
      final newId = await _api.restoreShare(
        shareId: session.shareId,
        passCodeToken: _passCodeTokens[session.shareId] ?? '',
        parentFolderId: tempDir,
        fileId: file.fid,
        accessToken: creds.accessToken,
        deviceId: creds.deviceId,
        captchaToken: creds.captchaToken,
        userId: creds.userId,
      );
      final link = await _api.getFileDetail(
        fileId: newId,
        accessToken: creds.accessToken,
        deviceId: creds.deviceId,
        captchaToken: creds.captchaToken,
        userId: creds.userId,
      );
      try {
        await _api.deleteFiles(
          ids: [newId],
          accessToken: creds.accessToken,
          deviceId: creds.deviceId,
          captchaToken: creds.captchaToken,
          userId: creds.userId,
        );
      } catch (_) {
        // 直链自带签名，清理失败不阻断
      }
      return DownloadLink(
        fid: newId,
        fileName: file.name,
        url: link.url,
        size: link.size == 0 ? file.size : link.size,
        cookie: '',
      );
    });
  }

  @override
  Future<void> saveShareFile({
    required Account account,
    required ShareSession session,
    required ShareFile file,
    required String toDirFid,
  }) => _withAuth(account, (creds) async {
    await _api.restoreShare(
      shareId: session.shareId,
      passCodeToken: _passCodeTokens[session.shareId] ?? '',
      parentFolderId: toDirFid,
      fileId: file.fid,
      accessToken: creds.accessToken,
      deviceId: creds.deviceId,
      captchaToken: creds.captchaToken,
      userId: creds.userId,
    );
  });

  @override
  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '',
  }) => _withAuth(
    account,
    (creds) => _api.getFiles(
      parentId: dirFid,
      accessToken: creds.accessToken,
      deviceId: creds.deviceId,
      captchaToken: creds.captchaToken,
      userId: creds.userId,
    ),
  );

  @override
  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) => _withAuth(
    account,
    (creds) => _api.getFileDetail(
      fileId: file.fid,
      accessToken: creds.accessToken,
      deviceId: creds.deviceId,
      captchaToken: creds.captchaToken,
      userId: creds.userId,
    ),
  );

  @override
  Future<void> createFolder({
    required Account account,
    required String parentFid,
    required String name,
  }) => _withAuth(
    account,
    (creds) => _api.createFolder(
      name: name,
      parentId: parentFid,
      accessToken: creds.accessToken,
      deviceId: creds.deviceId,
      captchaToken: creds.captchaToken,
      userId: creds.userId,
    ),
  );

  @override
  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) => _withAuth(
    account,
    (creds) => _api.renameFile(
      fileId: file.fid,
      name: newName,
      accessToken: creds.accessToken,
      deviceId: creds.deviceId,
      captchaToken: creds.captchaToken,
      userId: creds.userId,
    ),
  );

  @override
  Future<void> moveFiles({
    required Account account,
    required List<ShareFile> files,
    required String toDirFid,
  }) => _withAuth(
    account,
    (creds) => _api.moveFiles(
      ids: [for (final file in files) file.fid],
      toParentId: toDirFid,
      accessToken: creds.accessToken,
      deviceId: creds.deviceId,
      captchaToken: creds.captchaToken,
      userId: creds.userId,
    ),
  );

  @override
  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) => _withAuth(
    account,
    (creds) => _api.deleteFiles(
      ids: [for (final file in files) file.fid],
      accessToken: creds.accessToken,
      deviceId: creds.deviceId,
      captchaToken: creds.captchaToken,
      userId: creds.userId,
    ),
  );

  @override
  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) => _withAuth(
    account,
    (creds) => _api.upload(
      io: io,
      source: source,
      parentId: parentFid,
      accessToken: creds.accessToken,
      deviceId: creds.deviceId,
      captchaToken: creds.captchaToken,
      userId: creds.userId,
    ),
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
    final days = switch (expiredType) {
      2 => '1',
      3 => '7',
      4 => '30',
      _ => '-1',
    };
    return _withAuth(
      account,
      (creds) => _api.createShare(
        fileIds: [for (final file in files) file.fid],
        title: title,
        expirationDays: days,
        accessToken: creds.accessToken,
        deviceId: creds.deviceId,
        captchaToken: creds.captchaToken,
        userId: creds.userId,
        passCode: withPassword ? passcode : '',
      ),
    );
  }

  @override
  Future<QuotaInfo?> getQuota({required Account account}) => _withAuth(
    account,
    (creds) => _api.getQuota(
      accessToken: creds.accessToken,
      deviceId: creds.deviceId,
      captchaToken: creds.captchaToken,
      userId: creds.userId,
    ),
  );

  @override
  void dispose() => _api.dispose();
}
