/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:dio/dio.dart';

import '../../data/network/http_client.dart';
import '../../data/network/quark_constants.dart';
import '../../data/network/xunlei_web_credential.dart';
import 'login_spec.dart';

/// 各平台登录配置表。
///
/// 凭证判定条件来自 Android 版各 Constants 的 `isValidCookie`。
/// 昵称校验：夸克 / UC 有现成的 account/info 接口；其余平台先只做形态校验，
/// 登录成功后昵称显示为「已登录」。
final List<LoginSpec> loginSpecs = [
  LoginSpec(
    platformId: 'quark',
    displayName: '夸克网盘',
    loginUrl: 'https://pan.quark.cn/?fr=pc&platform=pc',
    source: CredentialSource.cookie,
    requiredCookies: const ['__pus', '__puus'],
    userAgent: QuarkConstants.userAgent,
    validate: (credential) => _accountInfoNickname(
      'https://pan.quark.cn/account/info',
      credential['cookie'] ?? '',
      QuarkConstants.apiUserAgent,
    ),
  ),
  LoginSpec(
    platformId: 'uc',
    displayName: 'UC 网盘',
    loginUrl: 'https://drive.uc.cn/',
    source: CredentialSource.cookie,
    requiredCookies: const ['__pus', '__puus'],
    validate: (credential) => _accountInfoNickname(
      'https://drive.uc.cn/account/info',
      credential['cookie'] ?? '',
      LoginSpec.defaultUserAgent,
    ),
  ),
  LoginSpec(
    platformId: 'baidu',
    displayName: '百度网盘',
    loginUrl: 'https://pan.baidu.com/',
    source: CredentialSource.cookie,
    requiredCookies: const ['BDUSS'],
  ),
  LoginSpec(
    platformId: 'pan115',
    displayName: '115 网盘',
    loginUrl: 'https://115.com/',
    source: CredentialSource.cookie,
    requiredCookies: const ['UID', 'CID', 'SEID'],
  ),
  LoginSpec(
    platformId: 'lanzou',
    displayName: '蓝奏云',
    loginUrl: 'https://accounts.woozooo.com/account.php',
    source: CredentialSource.cookie,
    requiredCookies: const ['ylogin'],
  ),
  LoginSpec(
    platformId: 'c139',
    displayName: '139 网盘',
    loginUrl: 'https://yun.139.com/m/#/login',
    source: CredentialSource.cookie,
    // 网页版直接下发 authorization，拿它当凭证
    requiredCookies: const ['authorization'],
  ),
  LoginSpec(
    platformId: 'pan123',
    displayName: '123 云盘',
    loginUrl: 'https://yun.123pan.cn/',
    source: CredentialSource.localStorage,
    storageKey: 'authorToken',
  ),
  LoginSpec(
    platformId: 'guangya',
    displayName: '光鸭云盘',
    loginUrl: 'https://www.guangyapan.com',
    source: CredentialSource.localStorage,
    apiOnly: true,
  ),
  LoginSpec(
    platformId: 'xunlei',
    displayName: '迅雷网盘',
    loginUrl: XunleiWebCredential.loginUrl,
    source: CredentialSource.localStorage,
    sampleScript: XunleiWebCredential.readScript,
    parseSample: XunleiWebCredential.parse,
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    validate: (credential) async {
      final nickname = (credential['nickname'] ?? '').trim();
      return nickname.isNotEmpty ? nickname : '已登录';
    },
  ),
];

/// 视频平台（登录页与判定条件一致，只是域不同）。
const _videoPlatforms = <(String, String, String, String)>[
  ('bilibili', '哔哩哔哩', 'https://passport.bilibili.com/login', 'SESSDATA'),
  ('douyin', '抖音', 'https://www.douyin.com/', 'sessionid'),
  ('xhs', '小红书', 'https://www.xiaohongshu.com/', 'web_session'),
  ('kuaishou', '快手', 'https://www.kuaishou.com/', 'kuaishou.web.cp.api_st'),
  ('weibo', '微博', 'https://weibo.com/login.php', 'SUB'),
  ('acfun', 'AcFun', 'https://www.acfun.cn/login/', 'acPasstoken'),
  ('pixiv', 'Pixiv', 'https://accounts.pixiv.net/login', 'PHPSESSID'),
];

List<LoginSpec> get videoLoginSpecs => [
      for (final (id, name, url, cookie) in _videoPlatforms)
        LoginSpec(
          platformId: 'video:$id',
          displayName: name,
          loginUrl: url,
          source: CredentialSource.cookie,
          requiredCookies: [cookie],
        ),
    ];

List<LoginSpec> get allLoginSpecs => [...loginSpecs, ...videoLoginSpecs];

LoginSpec? loginSpecFor(String platformId) {
  for (final spec in allLoginSpecs) {
    if (spec.platformId == platformId) return spec;
  }
  return null;
}

final Dio _dio = createApiDio();

/// GET account/info → data.nickname（夸克 / UC 共用同一形态）
Future<String?> _accountInfoNickname(
  String url,
  String cookie,
  String userAgent,
) async {
  if (cookie.isEmpty) return null;
  try {
    final response = await _dio.getUri(
      Uri.parse(url),
      options: Options(headers: {
        'Cookie': cookie,
        'User-Agent': userAgent,
      }),
    );
    final raw = response.data;
    final json = raw is Map<String, dynamic>
        ? raw
        : raw is String
            ? jsonDecode(raw) as Map<String, dynamic>
            : null;
    if (json == null) return null;
    if (json['success'] != true) return null;
    final data = json['data'];
    if (data is! Map) return null;
    final nickname = '${data['nickname'] ?? ''}'.trim();
    return nickname.isEmpty ? null : nickname;
  } catch (_) {
    return null;
  }
}
