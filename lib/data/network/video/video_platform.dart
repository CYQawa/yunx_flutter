/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 已实现的视频解析平台。
///
/// [id] 与 Kotlin 原版 `VideoPlatform.name` 一致，也是账号表 `platform` 字段的后缀
/// （完整形式为 `video:<id>`）。顺序沿用原版解析器注册表：免登录平台在前，需要登录的在后。
enum VideoPlatform {
  douyin(
    id: 'douyin',
    displayName: '抖音',
    loginUrl: 'https://www.douyin.com/',
    cookieDomain: 'douyin.com',
    cookieName: 'sessionid',
    needsLogin: false,
  ),
  kuaishou(
    id: 'kuaishou',
    displayName: '快手',
    loginUrl: 'https://www.kuaishou.com/',
    cookieDomain: 'kuaishou.com',
    cookieName: 'kuaishou.web.cp.api_st',
    needsLogin: false,
  ),
  weibo(
    id: 'weibo',
    displayName: '微博',
    loginUrl: 'https://weibo.com/login.php',
    cookieDomain: 'weibo.com',
    cookieName: 'SUB',
    needsLogin: false,
  ),
  acfun(
    id: 'acfun',
    displayName: 'AcFun',
    loginUrl: 'https://www.acfun.cn/login/',
    cookieDomain: 'acfun.cn',
    cookieName: 'acPasstoken',
    needsLogin: false,
  ),
  bilibili(
    id: 'bilibili',
    displayName: '哔哩哔哩',
    loginUrl: 'https://passport.bilibili.com/login',
    cookieDomain: 'bilibili.com',
    cookieName: 'SESSDATA',
    needsLogin: true,
  ),
  xhs(
    id: 'xhs',
    displayName: '小红书',
    // 与 Kotlin 一致：根地址会先跳信息流，登录入口必须直指 /login
    loginUrl: 'https://www.xiaohongshu.com/login',
    cookieDomain: 'xiaohongshu.com',
    cookieName: 'web_session',
    needsLogin: true,
  ),
  pixiv(
    id: 'pixiv',
    displayName: 'Pixiv',
    // Pixiv 的网页登录过不了 reCAPTCHA，只提供手动粘贴 Cookie
    loginUrl: '',
    cookieDomain: 'pixiv.net',
    cookieName: 'PHPSESSID',
    needsLogin: true,
    manualCookieOnly: true,
  );

  const VideoPlatform({
    required this.id,
    required this.displayName,
    required this.loginUrl,
    required this.cookieDomain,
    required this.cookieName,
    required this.needsLogin,
    this.manualCookieOnly = false,
  });

  final String id;
  final String displayName;
  final String loginUrl;
  final String cookieDomain;
  final String cookieName;

  /// 是否必须登录才能拿到完整内容；Pixiv 匿名也能解析部分作品，但仍标为需要登录。
  final bool needsLogin;

  /// 只支持手动粘贴 Cookie，不加载网页登录页。
  final bool manualCookieOnly;

  /// 账号表中的平台字段。
  String get accountPlatform => 'video:$id';

  /// 是否有可用的网页登录页。
  bool get hasWebLogin => loginUrl.isNotEmpty;

  static VideoPlatform? fromId(String id) {
    for (final platform in values) {
      if (platform.id == id) return platform;
    }
    return null;
  }

  /// 账号页展示顺序：免登录平台在前，需要登录的聚在最后（稳定排序）。
  static List<VideoPlatform> get accountOrder => [
    ...values.where((platform) => !platform.needsLogin),
    ...values.where((platform) => platform.needsLogin),
  ];
}
