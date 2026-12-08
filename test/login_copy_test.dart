/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/features/login/login_copy.dart';
import 'package:yunx/features/login/login_registry.dart';
import 'package:yunx/features/login/login_spec.dart';

LoginSpec _spec(String platformId) {
  final spec = loginSpecFor(platformId);
  expect(spec, isNotNull, reason: '平台 $platformId 应存在');
  return spec!;
}

void main() {
  test('网盘平台顺序与原版网盘页一致', () {
    expect(
      loginSpecs.map((spec) => spec.platformId).toList(),
      [
        'quark',
        'uc',
        'xunlei',
        'baidu',
        'c139',
        'pan123',
        'pan115',
        'guangya',
        'ilanzou',
        'lanzou',
      ],
    );
  });

  test('教程文案行数与标题逐平台对齐 strings_login.xml', () {
    expect(_spec('quark').copy.tutorialLines.length, 4);
    expect(_spec('uc').copy.tutorialLines.length, 4);
    expect(_spec('baidu').copy.tutorialLines.length, 4);
    expect(_spec('c139').copy.tutorialLines.length, 5);
    expect(_spec('pan115').copy.tutorialLines.length, 5);
    expect(_spec('pan123').copy.tutorialLines.length, 5);

    // 迅雷网页登录：标题是「网页登录说明」，不是「登录教程」
    expect(xunleiWebSpec.copy.tutorialTitle, '网页登录说明');
    expect(xunleiWebSpec.copy.tutorialLines.length, 5);
    expect(xunleiWebSpec.pageTitle, '迅雷网页登录');

    // 账号密码类平台：标题是「登录说明」
    expect(guangyaLoginCopy.tutorialTitle, '登录说明');
    expect(ilanzouLoginCopy.tutorialTitle, '登录说明');
    expect(lanzouLoginCopy.tutorialTitle, '登录说明');
    expect(guangyaLoginCopy.tutorialLines.length, 4);
    expect(ilanzouLoginCopy.tutorialLines.length, 3);
    expect(lanzouLoginCopy.tutorialLines.length, 3);
  });

  test('百度先弹风控提示，且必须勾选才能继续', () {
    final risk = _spec('baidu').copy.riskNotice;
    expect(risk, isNotNull);
    expect(risk!.title, '使用前请阅读');
    expect(risk.ackLabel, '我已阅读并了解上述风险');
    expect(risk.confirmLabel, '继续');
    expect(risk.lead, contains('风控'));
    // 其他平台不能误弹
    expect(_spec('quark').copy.riskNotice, isNull);
    expect(_spec('pan115').copy.riskNotice, isNull);
  });

  test('手动输入入口按平台区分 Cookie / Token / 凭据', () {
    expect(_spec('quark').copy.manualTitle, '手动输入 Cookie');
    expect(_spec('pan123').copy.manualTitle, '手动输入 Token');
    expect(_spec('pan123').copy.pasteHint, '粘贴 authorToken…');
    expect(_spec('pan123').copy.credentialLabel, 'Token');
    expect(_spec('xunlei').copy.manualTitle, '手动粘贴登录凭据');
    expect(_spec('xunlei').copy.pasteHint, '粘贴凭据 JSON…');
    expect(_spec('xunlei').copy.invalidMessage, '凭据无效或已过期，请确认复制的是完整内容');
    expect(_spec('ilanzou').copy.credentialLabel, 'appToken');
  });

  test('无效提示带平台必填字段', () {
    expect(_spec('baidu').copy.invalidMessage, contains('BDUSS='));
    expect(_spec('quark').copy.invalidMessage, contains('__pus='));
    expect(_spec('pan115').copy.invalidMessage, contains('UID'));
    expect(_spec('c139').copy.invalidMessage, contains('Os_SSo_Sid='));
  });

  test('视频平台可整理粘贴的 Cookie，Pixiv 只有手动入口', () {
    final bilibili = _spec('video:bilibili');
    expect(bilibili.copy.normalizePastedCookie, isTrue);
    expect(bilibili.copy.showRefresh, isTrue);
    expect(bilibili.copy.tutorialTitle, '登录教程');
    expect(bilibili.pageTitle, '哔哩哔哩 登录');
    // 第一条教程要带上平台名
    expect(bilibili.copy.lineAt(0, bilibili.displayName), contains('哔哩哔哩'));

    final pixiv = _spec('video:pixiv');
    expect(pixiv.copy.manualOnly, isTrue);
    expect(pixiv.copy.tutorialTitle, '登录教程');
    expect(pixiv.copy.formatReason('Pixiv'), contains('reCAPTCHA'));
    expect(pixiv.copy.formatHowto('Pixiv'), contains('开发者工具'));
  });

  test('视频平台顺序、登录校验与小红书桌面 viewport', () {
    expect(videoLoginSpecs.map((spec) => spec.platformId).toList(), [
      'video:douyin',
      'video:kuaishou',
      'video:weibo',
      'video:acfun',
      'video:bilibili',
      'video:xhs',
      'video:pixiv',
    ]);
    expect(_spec('video:xhs').loginViewportWidth, 1280);
    expect(_spec('video:bilibili').validate, isNotNull);
    expect(_spec('video:xhs').validate, isNotNull);
    expect(_spec('video:pixiv').validate, isNotNull);
    expect(_spec('video:douyin').validate, isNull);
    expect(_spec('video:pixiv').loginUrl, isEmpty);
  });

  test('登录方式按原版分配（光鸭/优享版/蓝奏云/迅雷不走网页登录）', () {
    expect(_spec('guangya').kind, LoginKind.guangya);
    expect(_spec('ilanzou').kind, LoginKind.ilanzou);
    expect(_spec('lanzou').kind, LoginKind.lanzou);
    expect(_spec('xunlei').kind, LoginKind.xunlei);
    expect(_spec('quark').kind, LoginKind.web);
    // 迅雷网页登录是独立 spec（从 API 登录页里的「网页登录」进入），平台仍是 xunlei
    expect(xunleiWebSpec.kind, LoginKind.web);
    expect(xunleiWebSpec.platformId, 'xunlei');
  });

  test('账号弹窗凭据标签：Cookie 型与 Token 型分开', () {
    expect(_spec('quark').copy.credentialLabel, 'Cookie');
    expect(_spec('lanzou').copy.credentialLabel, 'Cookie');
    expect(_spec('xunlei').copy.credentialLabel, 'Token');
    expect(_spec('xunlei').credentialKind.name, 'token');
    expect(_spec('quark').credentialKind.name, 'cookie');
  });
}
