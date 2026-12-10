/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../auth/account_repository.dart';
import '../network/baidu_api.dart';
import '../network/c139_api.dart';
import '../network/guangya_api.dart';
import '../network/ilanzou_api.dart';
import '../network/lanzou_api.dart';
import '../network/pan115_api.dart';
import '../network/pan123_api.dart';
import '../network/quark_constants.dart';
import '../network/quark_models.dart';
import '../network/share_platform.dart';
import '../network/uc_constants.dart';
import '../network/xunlei_api.dart';
import 'download_models.dart';

/// 按平台组装直链请求头；下载与在线预览必须共用这一份。
Map<String, String> buildDownloadHeaders({
  required SharePlatform platform,
  Account? account,
  required DownloadLink link,
}) {
  final headers = <String, String>{};
  final cookie = account?.cookie;
  switch (platform) {
    case SharePlatform.xunlei:
      headers['User-Agent'] = XunleiApi.appUa;
    case SharePlatform.baidu:
      if (cookie != null) headers['Cookie'] = cookie;
      headers['User-Agent'] = BaiduApi.uaNetdisk;
    case SharePlatform.c139:
      headers['User-Agent'] = C139Api.pcUa;
    case SharePlatform.pan115:
      final merged = [
        if (cookie != null && cookie.isNotEmpty) cookie,
        if (link.cookie.isNotEmpty) link.cookie,
      ].join('; ');
      if (merged.isNotEmpty) headers['Cookie'] = merged;
      headers['User-Agent'] = Pan115Api.clientUa;
      headers['Referer'] = Pan115Api.downloadReferer;
    case SharePlatform.pan123:
      headers['User-Agent'] = Pan123Api.webUserAgent;
      headers['Referer'] = Pan123Api.downloadReferer;
    case SharePlatform.guangya:
      headers['User-Agent'] = GuangYaApi.webUserAgent;
      headers['Referer'] = '${GuangYaApi.webSite}/';
    case SharePlatform.ilanzou:
      headers['User-Agent'] = ILanzouApi.webUa;
      headers['Referer'] = '${ILanzouApi.webSite}/';
      headers['Origin'] = ILanzouApi.webSite;
    case SharePlatform.lanzou:
      headers['User-Agent'] = LanzouApi.webUa;
      final host = Uri.tryParse(link.url)?.origin ?? 'https://pan.lanzoui.com';
      headers['Referer'] = '$host/';
      headers['Cookie'] = LanzouApi.downloadCookie;
    case SharePlatform.uc:
      final useGuest = cookie == null || cookie.isEmpty;
      final guest = link.cookie;
      if (useGuest && guest.isNotEmpty) headers['Cookie'] = guest;
      if (!useGuest) headers['Cookie'] = cookie;
      headers['User-Agent'] = useGuest
          ? UCConstants.guestUa
          : UCConstants.userAgent;
      if (useGuest) headers['Sec-Ch-Ua'] = UCConstants.guestSecChUa;
      headers['Referer'] = UCConstants.downloadReferer;
      headers['Origin'] = UCConstants.webOrigin;
    case SharePlatform.quark:
      final guest = link.cookie;
      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      } else if (guest.isNotEmpty) {
        headers['Cookie'] = guest;
      }
      headers['User-Agent'] = QuarkConstants.apiUserAgent;
      headers['Referer'] = 'https://pan.quark.cn/';
    case SharePlatform.github:
      if (cookie != null && cookie.isNotEmpty) headers['Cookie'] = cookie;
      headers['User-Agent'] = 'YunX';
  }
  return headers;
}

/// 直链与请求头必须成对传递，避免多账号之间串 Cookie。
DownloadRequest buildDownloadRequest({
  required SharePlatform platform,
  Account? account,
  required DownloadLink link,
  String? fileName,
  int? size,
}) {
  return DownloadRequest(
    url: link.url,
    fileName: fileName ?? link.fileName,
    headers: buildDownloadHeaders(
      platform: platform,
      account: account,
      link: link,
    ),
    platform: platform.name,
    accountId: account?.id,
    cleanupDirFid: link.cleanupDirFid,
    isHls: link.isHls,
    totalSize: size ?? link.size,
  );
}
