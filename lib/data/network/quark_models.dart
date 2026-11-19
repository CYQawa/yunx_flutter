/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

// 服务端字段类型不稳定（时间戳是 int、dir 有时是 bool 有时是 0/1），
// 一律走容错解析，避免一个字段类型变化就把整页打崩。
String _str(Object? value) => value?.toString() ?? '';

int _int(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

bool _bool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  return '$value'.toLowerCase() == 'true';
}

/// 分享访问凭证。
class ShareSession {
  const ShareSession({
    required this.stoken,
    required this.title,
    this.shareId = '',
    this.firstFid = '',
  });

  final String shareId;
  final String stoken;
  final String title;
  final String firstFid;
}

/// 列表行缩略图（地址 + 取图请求头）。
class FileThumbnail {
  const FileThumbnail({required this.url, this.headers = const {}});

  final String url;
  final Map<String, String> headers;
}

/// 分享 / 个人网盘里的一个条目（文件或文件夹）。
class ShareFile {
  const ShareFile({
    required this.fid,
    required this.name,
    required this.size,
    required this.isDir,
    required this.fidToken,
    required this.updatedAt,
    this.parentFid = '',
    this.thumbnail,
  });

  final String fid;
  final String name;
  final int size;
  final bool isDir;

  /// 取直链时必须带上（服务端按它校验可下载性）
  final String fidToken;
  final String updatedAt;
  final String parentFid;
  final FileThumbnail? thumbnail;

  factory ShareFile.fromJson(Map<String, dynamic> json) {
    return ShareFile(
      fid: _str(json['fid']),
      name: _str(json['file_name']).isEmpty
          ? _str(json['fname'])
          : _str(json['file_name']),
      size: json.containsKey('size')
          ? _int(json['size'])
          : _int(json['fsize']),
      isDir: _bool(json['dir']) || _int(json['isdir']) == 1,
      fidToken: _str(json['share_fid_token']).isEmpty
          ? _str(json['fid_token'])
          : _str(json['share_fid_token']),
      updatedAt: _str(json['updated_at']).isEmpty
          ? _str(json['modify_time'])
          : _str(json['updated_at']),
      parentFid: _str(json['pdir_fid']),
    );
  }
}

/// 直链结果。
class DownloadLink {
  const DownloadLink({
    required this.fid,
    required this.fileName,
    required this.url,
    required this.size,
    required this.cookie,
    this.isHls = false,
    this.cleanupDirFid,
  });

  final String fid;
  final String fileName;
  final String url;
  final int size;

  /// 直链签名绑定取链时的游客 Cookie（`__pugs=...`）；下载时必须带上
  final String cookie;

  /// UC play 转码流（m3u8）时置 true
  final bool isHls;

  /// 夸克临时转存目录：下载完成后可删除（当前只做取链，先保留）
  final String? cleanupDirFid;

  String get guestCookie => cookie;
}

/// 创建分享后的链接信息。
class ShareInfo {
  const ShareInfo({
    required this.shareUrl,
    required this.passcode,
    required this.pwdId,
    required this.title,
    required this.expiredType,
    this.warning,
  });

  final String shareUrl;
  final String passcode;
  final String pwdId;
  final String title;
  final int expiredType;
  final String? warning;
}

/// 网盘空间详情（字节）。
class QuotaInfo {
  const QuotaInfo({
    required this.used,
    required this.total,
    this.usedInTrash = 0,
  });

  final int used;
  final int total;
  final int usedInTrash;

  int get free => (total - used).clamp(0, total);
}


/// 网盘接口错误：带服务端错误码与可读消息。
class DriveApiException implements Exception {
  const DriveApiException(this.message, [this.code]);

  final String message;
  final int? code;

  @override
  String toString() => message;
}

/// 夸克接口错误（保留原类名，内部复用通用错误结构）。
class QuarkApiException extends DriveApiException {
  const QuarkApiException(super.message, [super.code]);
}
