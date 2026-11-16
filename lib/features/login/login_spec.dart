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
    this.sampleScript,
    this.parseSample,
    this.validate,
    this.apiOnly = false,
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

  /// 自定义采样脚本（返回 encodeURIComponent 后的 JSON）；为空则按 storageKey 读单值
  final String? sampleScript;

  /// 把采样到的原始文本解析成凭证；返回空 Map 表示还不是有效登录态
  final Map<String, String> Function(String raw)? parseSample;

  /// 网络校验，成功返回昵称；为空表示只做形态校验
  final Future<String?> Function(Map<String, String> credential)? validate;

  final String userAgent;

  /// 原版只提供账号密码（API）登录、没有网页登录入口
  final bool apiOnly;

  CredentialKind get kind => source == CredentialSource.cookie
      ? CredentialKind.cookie
      : CredentialKind.token;

  /// 凭证形态是否像"已登录"（不发网络请求）
  bool isPlausible(Map<String, String> credential) {
    if (credential.isEmpty) return false;
    // 自定义解析器已经做过字段校验
    if (parseSample != null) return true;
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
