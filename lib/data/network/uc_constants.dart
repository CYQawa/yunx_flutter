/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// UC 网盘接口常量（对齐 Android 版 UCConstants.kt；与夸克同构，域名/参数不同）。
abstract final class UCConstants {
  static const String apiBase = 'https://pc-api.uc.cn';
  static const String webOrigin = 'https://drive.uc.cn';
  static const String downloadReferer = '$webOrigin/';

  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

  static const String cloudUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) uc-cloud-drive/1.6.1 Chrome/100.0.4896.160 '
      'Electron/18.3.5.16-b62cf9c50d Safari/537.36 Channel/ucpan_other_ch';

  static const String guestUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) uc-cloud-drive/2.5.20 Chrome/100.0.4896.160 '
      'Electron/18.3.5.4-b478491100 Safari/537.36 Channel/pckk_other_ch';

  static const String guestSecChUa =
      '"Not=A?Brand";v="99", "Chromium";v="100", "Google Chrome";v="100"';

  static const String shareTokenUrl =
      '$apiBase/1/clouddrive/share/sharepage/token?pr=UCBrowser&fr=pc';

  static const String transferShareDetailUrl =
      '$apiBase/1/clouddrive/transfer_share/detail?entry=ft&fr=pc&pr=UCBrowser';

  static const String downloadUrl =
      '$apiBase/1/clouddrive/file/download?entry=ft&fr=pc&pr=UCBrowser';

  static const String cloudDownloadUrl = '$apiBase/1/clouddrive/file/download';

  static const String videoPreviewUrl =
      '$apiBase/1/clouddrive/share/sharepage/video_preview';

  static const String playUrl =
      '$apiBase/1/clouddrive/file/v2/play/project?pr=UCBrowser&fr=pc';

  static const String fileUrl = '$apiBase/1/clouddrive/file?pr=UCBrowser&fr=pc';

  static const String cloudFileSortUrl =
      '$apiBase/1/clouddrive/file/sort?pr=UCBrowser&fr=pc';

  static const String saveUrl =
      '$apiBase/1/clouddrive/share/sharepage/save?pr=UCBrowser&fr=pc';

  static const String taskUrl = '$apiBase/1/clouddrive/task?pr=UCBrowser&fr=pc';

  static const String renameUrl =
      '$apiBase/1/clouddrive/file/rename?pr=UCBrowser&fr=pc';

  static const String moveUrl =
      '$apiBase/1/clouddrive/file/move?pr=UCBrowser&fr=pc';

  static const String shareCreateUrl =
      '$apiBase/1/clouddrive/share?pr=UCBrowser&fr=pc';

  static const String shareInfoUrl =
      '$apiBase/1/clouddrive/share/password?pr=UCBrowser&fr=pc';

  static const String deleteUrl =
      '$apiBase/1/clouddrive/file/delete?pr=UCBrowser&fr=pc';

  static const String memberUrl =
      '$apiBase/1/clouddrive/member?pr=UCBrowser&fr=pc&fetch_subscribe=true&_ch=home';

  static const String configUrl =
      '$apiBase/1/clouddrive/config?pr=UCBrowser&fr=pc';

  static const String defaultPdirFid = '0';
  static const String tempDirName = 'YunX临时转存';
  static const String thumbnailHost = 'pc-api.uc.cn';

  static const int codeGuestSizeLimit = 23018;
  static const int codeLoginRequired = 31001;
}
