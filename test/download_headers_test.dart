/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/download/download_headers.dart';
import 'package:yunx/data/network/lanzou_api.dart';
import 'package:yunx/data/network/quark_constants.dart';
import 'package:yunx/data/network/quark_models.dart';
import 'package:yunx/data/network/share_platform.dart';
import 'package:yunx/data/network/uc_constants.dart';

Account _account(String cookie) {
  return Account(
    id: 'account',
    platform: 'uc',
    nickname: '测试',
    remark: '',
    isPrimary: true,
    kind: CredentialKind.cookie,
    credential: {'cookie': cookie},
    status: AccountStatus.active,
    updatedAt: DateTime(2026),
  );
}

DownloadLink _link(String cookie) {
  return DownloadLink(
    fid: 'fid',
    fileName: 'video.mp4',
    url: 'https://cdn.example.com/video.mp4',
    size: 1,
    cookie: cookie,
  );
}

void main() {
  test('UC 游客预览头与下载头一致', () {
    final link = _link('guest-cookie');
    final headers = buildDownloadHeaders(
      platform: SharePlatform.uc,
      link: link,
    );
    expect(headers['Cookie'], 'guest-cookie');
    expect(headers['User-Agent'], UCConstants.guestUa);
    expect(headers['Referer'], UCConstants.downloadReferer);
    expect(headers['Origin'], UCConstants.webOrigin);
    expect(headers['Sec-Ch-Ua'], UCConstants.guestSecChUa);
  });

  test('UC 登录态优先使用账号 Cookie', () {
    final headers = buildDownloadHeaders(
      platform: SharePlatform.uc,
      account: _account('user-cookie'),
      link: _link('guest-cookie'),
    );
    expect(headers['Cookie'], 'user-cookie');
    expect(headers['User-Agent'], UCConstants.userAgent);
    expect(headers.containsKey('Sec-Ch-Ua'), isFalse);
  });

  test('夸克登录与蓝奏静态头', () {
    final quark = buildDownloadHeaders(
      platform: SharePlatform.quark,
      account: _account('quark-cookie'),
      link: _link(''),
    );
    expect(quark['Cookie'], 'quark-cookie');
    expect(quark['User-Agent'], QuarkConstants.apiUserAgent);
    expect(quark['Referer'], 'https://pan.quark.cn/');

    final lanzou = buildDownloadHeaders(
      platform: SharePlatform.lanzou,
      link: _link(''),
    );
    expect(lanzou['User-Agent'], LanzouApi.webUa);
    expect(lanzou['Cookie'], LanzouApi.downloadCookie);
    expect(lanzou['Referer'], endsWith('/'));
  });

  test('下载请求头直接复用预览头构造器', () {
    final link = _link('guest-cookie');
    final request = buildDownloadRequest(
      platform: SharePlatform.uc,
      link: link,
    );
    final headers = buildDownloadHeaders(
      platform: SharePlatform.uc,
      link: link,
    );
    expect(request.headers, headers);
    expect(request.isHls, isFalse);
  });
}
