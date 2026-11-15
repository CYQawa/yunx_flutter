/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 分享访问凭证。
class ShareSession {
  const ShareSession({
    required this.stoken,
    required this.title,
    required this.firstFid,
  });

  final String stoken;
  final String title;
  final String firstFid;
}

/// 分享里的一个条目（文件或文件夹）。
class ShareFile {
  const ShareFile({
    required this.fid,
    required this.name,
    required this.size,
    required this.isDir,
    required this.fidToken,
    required this.updatedAt,
  });

  final String fid;
  final String name;
  final int size;
  final bool isDir;

  /// 取直链时必须带上（服务端按它校验可下载性）
  final String fidToken;
  final String updatedAt;

  factory ShareFile.fromJson(Map<String, dynamic> json) {
    return ShareFile(
      fid: json['fid'] as String? ?? '',
      name: json['file_name'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      isDir: json['dir'] as bool? ?? false,
      fidToken: json['share_fid_token'] as String? ?? '',
      updatedAt: json['updated_at'] as String? ?? '',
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
  });

  final String fid;
  final String fileName;
  final String url;
  final int size;

  /// 直链签名绑定取链时的游客 Cookie（`__pugs=...`）；下载时必须带上
  final String cookie;
}

/// 夸克接口错误：带服务端错误码与可读消息。
class QuarkApiException implements Exception {
  const QuarkApiException(this.message, [this.code]);

  final String message;
  final int? code;

  @override
  String toString() => message;
}
