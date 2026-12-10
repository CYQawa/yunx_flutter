/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 认证备份业务异常。密码错误、文件损坏、用户取消等都在这里统一成中文文案。
class AuthBackupException implements Exception {
  const AuthBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}
