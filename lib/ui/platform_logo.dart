/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 平台图标资源。未收录的平台返回 null，调用方回落到文字头像。
String? platformLogo(String id) => switch (id) {
      'quark' => 'assets/platforms/logo_quark.png',
      'uc' => 'assets/platforms/logo_uc.png',
      'xunlei' => 'assets/platforms/logo_xunlei.png',
      'baidu' => 'assets/platforms/logo_baidu.png',
      'c139' => 'assets/platforms/logo_c139.png',
      'pan123' => 'assets/platforms/logo_123pan.png',
      'pan115' => 'assets/platforms/logo_pan115.png',
      'guangya' => 'assets/platforms/logo_guangya.png',
      'ilanzou' => 'assets/platforms/logo_ilanzou.png',
      'lanzou' => 'assets/platforms/logo_lanzou.png',
      'github' => 'assets/platforms/logo_github.png',
      'douyin' => 'assets/platforms/logo_douyin.png',
      'xhs' => 'assets/platforms/logo_xhs.png',
      'kuaishou' => 'assets/platforms/logo_kuaishou.png',
      'weibo' => 'assets/platforms/logo_weibo.png',
      'acfun' => 'assets/platforms/logo_acfun.png',
      'bilibili' => 'assets/platforms/logo_bilibili.png',
      'pixiv' => 'assets/platforms/logo_pixiv.png',
      _ => null,
    };
