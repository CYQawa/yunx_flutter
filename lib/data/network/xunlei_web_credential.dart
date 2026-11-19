/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

/// 迅雷网页登录凭证（严格对齐 Android 版 XunleiWebCredential）。
///
/// 网页把登录态写进 localStorage 的 `credentials_<clientId>`，session 分账号时
/// 还带 `current_sub` 后缀；另有 `captcha_<clientId>` 保存短期验证码令牌、
/// 以及 `deviceid` Cookie。三者合一才是完整登录态。
abstract final class XunleiWebCredential {
  static const String clientId = 'Xqp0kJBXWhwaTpB6';

  /// 网页登录的 token 属于网页 OAuth 客户端，刷新时必须换用网页 client_id
  static const String authType = 'webToken';
  static const String storageKey = 'credentials_$clientId';
  static const String captchaKey = 'captcha_$clientId';
  static const String loginUrl = 'https://pan.xunlei.com/';

  /// 网页版桌面 UA / 客户端提示：刷新网页 token 时必须与 client_id 成套使用，
  /// 只改 UA 不同步 Sec-CH-UA 会被判成移动端而冲突（对应原版 DESKTOP_* 常量）。
  static const String desktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const String desktopSecChUa =
      '"Google Chrome";v="131", "Chromium";v="131", "Not_A Brand";v="24"';
  static const String desktopSecChUaMobile = '?0';
  static const String desktopSecChUaPlatform = '"Windows"';

  /// 读取登录态：返回 encodeURIComponent 后的 JSON（空串 = 还没登录）
  static String get readScript => '''
(function(){try{
  var prefix='$storageKey';
  var sub=localStorage.getItem('current_sub');
  var raw=sub?localStorage.getItem(prefix+'@'+sub):localStorage.getItem(prefix);
  if(!raw)return '';
  var data=JSON.parse(raw);
  if(!data||typeof data!=='object'||Array.isArray(data))return '';
  if(sub&&data.sub&&String(data.sub)!==sub)return '';
  try{
    var c=JSON.parse(localStorage.getItem('$captchaKey')||'{}');
    if(c&&c.token&&Date.parse(c.expires_at)>Date.now())data.captcha_token=c.token;
  }catch(e){}
  try{
    var all=document.cookie.split(';');
    for(var i=0;i<all.length;i++){
      var s=all[i].trim();
      if(s.indexOf('deviceid=')!==0)continue;
      var d=decodeURIComponent(s.slice(9));
      data.device_id=(d.indexOf('.')>-1&&d.length>32)?d.split('.')[1].slice(0,32):d;
      break;
    }
  }catch(e){}
  return encodeURIComponent(JSON.stringify(data));
}catch(e){return ''}})()
''';

  /// token 合法性：长度 16–16384、字符集受限、排除字符串化的 null/undefined
  static bool isValidToken(String value) {
    if (value.length < 16 || value.length > 16384) return false;
    if (value == 'null' || value == 'undefined') return false;
    return RegExp(r'^[A-Za-z0-9._~+/=-]+$').hasMatch(value);
  }

  /// 把采样到的 JSON 解析成凭证；任何一个 token 不合法都整体判失败。
  ///
  /// 网页登录过程中会把中间态写进 localStorage，不能当成登录成功。
  static Map<String, String> parse(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return const {};

    // 形态 2：外层是 JSON 字符串字面量 → 还原内容
    if (text.startsWith('"')) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is String) text = decoded.trim();
      } on FormatException {
        return const {};
      }
    }
    if (text.isEmpty) return const {};

    // 形态 3：不是 JSON 对象 → 按裸 token 处理
    if (!text.startsWith('{')) {
      final token = _stripBearer(text);
      return isValidToken(token)
          ? {'accessToken': token}
          : const <String, String>{};
    }

    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return const {};
    }
    if (decoded is! Map) return const {};

    // 拆掉 {data:{...}} 这层包装
    final fields = <String, String>{};
    void collect(Map<dynamic, dynamic> map) {
      map.forEach((key, value) {
        if (value is Map) {
          collect(value);
        } else if (value is String || value is num) {
          fields['$key'] = '$value';
        }
      });
    }

    collect(decoded);

    final access = _pick(fields, ['access_token', 'accessToken']);
    final refresh = _pick(fields, ['refresh_token', 'refreshToken']);
    if (access.isNotEmpty && !isValidToken(access)) return const {};
    if (refresh.isNotEmpty && !isValidToken(refresh)) return const {};
    if (access.isEmpty && refresh.isEmpty) return const {};

    final captcha = _pick(fields, ['captcha_token', 'captchaToken']);
    return {
      if (access.isNotEmpty) 'accessToken': access,
      if (refresh.isNotEmpty) 'refreshToken': refresh,
      'deviceId': _pick(fields, ['device_id', 'deviceId']),
      if (isValidToken(captcha)) 'captchaToken': captcha,
      'userId': _pick(fields, ['user_id', 'userId', 'sub']),
      'nickname': _pick(fields, ['nick_name', 'nickname', 'name', 'user_name']),
    };
  }

  static String _pick(Map<String, String> fields, List<String> keys) {
    for (final key in keys) {
      final value = fields[key];
      if (value != null && value.isNotEmpty) return value;
    }
    return '';
  }

  static String _stripBearer(String value) =>
      value.trim().replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '').trim();
}
