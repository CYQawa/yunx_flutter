/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 夸克网盘接口常量（对齐 Android 版 QuarkConstants.kt）。
abstract final class QuarkConstants {
  static const String apiBase = 'https://drive-pc.quark.cn';

  /// 网页登录用 UA（登录页按 PC 客户端形态渲染，与接口 UA 不同）
  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36 QuarkPC/6.0.8.649';

  /// 业务接口固定 UA：服务端按 UA 区分客户端能力
  static const String apiUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) quark-cloud-drive/2.5.20 Chrome/100.0.4896.160 '
      'Electron/18.3.5.12-a038f7b798 Safari/537.36 Channel/pckk_other_ch';

  static const String shareTokenUrl =
      '$apiBase/1/clouddrive/share/sharepage/token?pr=ucpro&fr=pc';

  static const String shareDetailUrl =
      '$apiBase/1/clouddrive/share/sharepage/detail?pr=ucpro&fr=pc';

  static const String shareSaveUrl =
      '$apiBase/1/clouddrive/share/sharepage/save?pr=ucpro&fr=pc';

  static const String sharePasswordUrl =
      '$apiBase/1/clouddrive/share/password?pr=ucpro&fr=pc&uc_param_str=';

  static const String shareCreateUrl =
      '$apiBase/1/clouddrive/share?pr=ucpro&fr=pc&uc_param_str=';

  static const String fileUrl = '$apiBase/1/clouddrive/file?pr=ucpro&fr=pc';

  static const String cloudFileSortUrl =
      '$apiBase/1/clouddrive/file/sort?pr=ucpro&fr=pc';

  static const String taskUrl =
      '$apiBase/1/clouddrive/task?pr=ucpro&fr=pc';

  static const String deleteUrl =
      '$apiBase/1/clouddrive/file/delete?pr=ucpro&fr=pc&uc_param_str=';

  static const String renameUrl =
      '$apiBase/1/clouddrive/file/rename?pr=ucpro&fr=pc&uc_param_str=';

  static const String moveUrl =
      '$apiBase/1/clouddrive/file/move?pr=ucpro&fr=pc&uc_param_str=';

  static const String memberUrl =
      '$apiBase/1/clouddrive/member?pr=ucpro&fr=pc&fetch_subscribe=true&_ch=home';

  static const String configUrl = '$apiBase/1/clouddrive/config?pr=ucpro&fr=pc';

  static const String downloadUrl =
      '$apiBase/1/clouddrive/file/download?pr=ucpro&fr=pc&sys=win32&ve=3.23.2';

  /// 分享根目录
  static const String defaultPdirFid = '0';

  /// 临时转存目录名
  static const String tempDirName = 'YunX临时转存';

  /// 缩略图域名（只有该域名才带账号 Cookie）
  static const String thumbnailHost = 'drive-pc.quark.cn';

  /// 游客取链超出大小上限
  static const int codeGuestSizeLimit = 23018;

  /// 需要登录
  static const int codeLoginRequired = 31001;
}
