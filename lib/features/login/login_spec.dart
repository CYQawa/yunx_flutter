/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../../data/auth/account_repository.dart';
import 'login_copy.dart';

/// 凭证来源。
enum CredentialSource { cookie, localStorage }

/// 登录页形态（原版一个平台一个登录页，不能混用）。
///
/// - [web]：内置 WebView 打开官网登录（夸克 / UC / 百度 / 115 / 139 / 123 / 视频平台）
/// - [guangya]：光鸭账号密码 + 短信验证码（原版无网页登录）
/// - [ilanzou]：蓝奏云优享版账号密码（原版无网页登录）
/// - [lanzou]：蓝奏云账号密码（原版无网页登录）
/// - [xunlei]：迅雷账号密码 / 短信 / 安全验证，页面内另有「网页登录」入口
enum LoginKind { web, pan123, guangya, ilanzou, lanzou, xunlei }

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
    this.kind = LoginKind.web,
    this.userAgent = defaultUserAgent,
    this.copy = const LoginCopy(),
    this.pageTitle,
    this.plausible,
    this.loginViewportWidth,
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

  /// 登录页形态
  final LoginKind kind;

  /// 原版只提供账号密码（API）登录、没有网页登录入口
  bool get apiOnly => kind != LoginKind.web;

  /// 登录页文案：教程 / 手动入口 / 风控提示
  final LoginCopy copy;

  /// 覆盖页面标题（默认「<平台>登录」；迅雷网页登录有独立标题）
  final String? pageTitle;

  /// 登录页强制使用的桌面 viewport 宽度；null 表示沿用页面自己的 viewport。
  ///
  /// 小红书的登录页是固定 440px 宽的容器，手机 WebView 会裁掉右侧确认按钮，
  /// 与 Kotlin 版一样覆盖成 1280px 后使用桌面双栏登录页。
  final int? loginViewportWidth;

  String get title => pageTitle ?? '$displayName登录';

  CredentialKind get credentialKind => source == CredentialSource.cookie
      ? CredentialKind.cookie
      : CredentialKind.token;

  /// 自定义形态判定（原版各平台 `isValidCookie` 里带「或」逻辑时用）
  final bool Function(Map<String, String> credential)? plausible;

  /// 凭证形态是否像"已登录"（不发网络请求）
  bool isPlausible(Map<String, String> credential) {
    if (credential.isEmpty) return false;
    final custom = plausible;
    if (custom != null) return custom(credential);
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
