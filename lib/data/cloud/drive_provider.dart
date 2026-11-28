/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../auth/account_repository.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';

/// 一个网盘的完整能力入口：分享解析 + 个人网盘。
///
/// UI 只依赖这个接口，各平台在 `data/cloud/` 下各实现一份，避免把十套接口
/// 的字段差异漏进页面。暂不支持的能力抛 [DriveApiException]。
abstract class DriveProvider {
  SharePlatform get platform;

  /// 未登录也能浏览分享列表
  bool get supportsGuestBrowse => false;

  /// 未登录也能直接取分享直链（夸克 / UC）
  bool get supportsGuestDownload => false;

  /// 个人网盘
  bool get supportsCloud => false;

  /// 创建分享链接
  bool get supportsShareCreate => false;

  /// 支持把分享文件转存到个人网盘
  bool get supportsShareSave => false;

  /// 支持上传文件到个人网盘
  bool get supportsUpload => false;

  /// 不支持上传时展示给用户的原因。
  String? get uploadUnsupportedReason => null;

  /// 不支持转存时展示给用户的原因（例如蓝奏云分享只能先下载再上传）。
  String? get shareSaveUnsupportedReason => null;

  /// 个人网盘根目录 fid（大多数平台是 "0"，光鸭是空串）。
  String get rootFid => '0';

  /// 个人网盘里进入文件夹时使用的目录标识。
  /// 多数平台是 fid；百度云盘是绝对路径（存在 fidToken 字段）。
  String cloudFolderId(ShareFile file) => file.fid;

  /// 分享有效期档位：整数为 UI 中性码，具体平台值由实现层转换
  List<ShareExpireOption> get shareExpireOptions => const [
    ShareExpireOption.forever,
    ShareExpireOption.oneDay,
    ShareExpireOption.sevenDays,
    ShareExpireOption.thirtyDays,
  ];

  /// 创建分享时的提取码规则（对齐 Kotlin `PasscodeMode`）。
  SharePasscodeMode get sharePasscodeMode => SharePasscodeMode.optional;

  Future<ShareSession> createShareSession({
    required String shareId,
    String? pwd,
    Account? account,
  });

  Future<List<ShareFile>> listShareFiles({
    required ShareSession session,
    required String dirFid,
    Account? account,
  });

  Future<DownloadLink> getShareDownloadLink({
    required ShareSession session,
    required ShareFile file,
    Account? account,
  });

  Future<List<ShareFile>> listCloudFiles({
    required Account account,
    String dirFid = '0',
  }) => Future.error(const DriveApiException('该平台暂不支持个人网盘'));

  Future<DownloadLink> getCloudDownloadLink({
    required Account account,
    required ShareFile file,
  }) => Future.error(const DriveApiException('该平台暂不支持个人网盘取链'));

  Future<void> createFolder({
    required Account account,
    required String parentFid,
    required String name,
  }) => Future.error(const DriveApiException('该平台暂不支持新建文件夹'));

  Future<void> renameFile({
    required Account account,
    required ShareFile file,
    required String newName,
  }) => Future.error(const DriveApiException('该平台暂不支持重命名'));

  Future<void> moveFiles({
    required Account account,
    required List<ShareFile> files,
    required String toDirFid,
  }) => Future.error(const DriveApiException('该平台暂不支持移动'));

  Future<void> deleteFiles({
    required Account account,
    required List<ShareFile> files,
  }) => Future.error(const DriveApiException('该平台暂不支持删除'));

  Future<void> uploadFile({
    required Account account,
    required String parentFid,
    required List<String> parentPath,
    required UploadSource source,
    required UploadIo io,
  }) => Future.error(const DriveApiException('该平台暂不支持上传'));

  Future<void> saveShareFile({
    required Account account,
    required ShareSession session,
    required ShareFile file,
    required String toDirFid,
  }) => Future.error(const DriveApiException('该平台暂不支持转存'));

  Future<ShareInfo> createShare({
    required Account account,
    required List<ShareFile> files,
    required String title,
    required bool withPassword,
    required String passcode,
    required int expiredType,
  }) => Future.error(const DriveApiException('该平台暂不支持创建分享'));

  Future<QuotaInfo?> getQuota({required Account account}) async => null;

  void dispose() {}
}

/// 分享提取码规则：各平台创建分享时的差异。
enum SharePasscodeMode {
  /// 可选：用户自行勾选是否设置提取码（夸克 / UC / 123 / 光鸭等）
  optional,

  /// 必须：4 位提取码不能为空（百度）
  required,

  /// 必须带提取码，但可留空由服务端生成（迅雷）
  requiredOrAuto,

  /// 服务端生成，界面不提供输入（139 / 115）
  serverGenerated,
}

/// UI 中性有效期码：各平台实现层再映射成自己的取值域。
class ShareExpireOption {
  const ShareExpireOption(this.label, this.value);

  final String label;
  final int value;

  static const forever = ShareExpireOption('永久', 1);
  static const oneDay = ShareExpireOption('1 天', 2);
  static const sevenDays = ShareExpireOption('7 天', 3);
  static const thirtyDays = ShareExpireOption('30 天', 4);
}
