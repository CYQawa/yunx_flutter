/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../../data/auth/account_repository.dart';

/// 凭证来源。
enum CredentialSource { cookie, localStorage }

/// 一个平台的登录配置。
///
/// 采样与落库流程对所有平台统一，各平台只描述：登录页、凭证从哪来、怎样算登录成功。
class LoginSpec {
  const LoginSpec({
    required this.platformId,
    required this.displayName,
    required this.loginUrl,
    required this.source,
    this.requiredCookies = const [],
    this.storageKey,
    this.validate,
    this.userAgent = defaultUserAgent,
  });

  /// 与账号表 platform 字段一致；视频平台形如 `video:bilibili`
  final String platformId;
  final String displayName;
  final String loginUrl;
  final CredentialSource source;

  /// cookie 型：必须同时存在且非空的 cookie 名
  final List<String> requiredCookies;

  /// localStorage 型：读取的键
  final String? storageKey;

  /// 网络校验，成功返回昵称；为空表示只做形态校验
  final Future<String?> Function(Map<String, String> credential)? validate;

  final String userAgent;

  CredentialKind get kind => source == CredentialSource.cookie
      ? CredentialKind.cookie
      : CredentialKind.token;

  /// 凭证形态是否像"已登录"（不发网络请求）
  bool isPlausible(Map<String, String> credential) {
    switch (source) {
      case CredentialSource.cookie:
        final cookie = credential['cookie'] ?? '';
        if (cookie.isEmpty) return false;
        return requiredCookies.every((name) {
          final marker = '$name=';
          final index = cookie.indexOf(marker);
          if (index < 0) return false;
          final rest = cookie.substring(index + marker.length);
          final value = rest.split(';').first.trim();
          return value.isNotEmpty;
        });
      case CredentialSource.localStorage:
        final value = credential['accessToken'] ?? '';
        return value.length >= 8;
    }
  }

  static const String defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36';
}
