/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/network/xunlei_web_credential.dart';

void main() {
  const access = 'abcdef0123456789abcdef';
  const refresh = 'fedcba9876543210fedcba';

  test('标准 snake_case 字段', () {
    final raw = jsonEncode({
      'access_token': access,
      'refresh_token': refresh,
      'device_id': 'dev123',
      'nick_name': '老迅雷',
    });
    final credential = XunleiWebCredential.parse(raw);
    expect(credential['accessToken'], access);
    expect(credential['refreshToken'], refresh);
    expect(credential['deviceId'], 'dev123');
    expect(credential['nickname'], '老迅雷');
  });

  test('camelCase 与嵌套 data 都能解析', () {
    final raw = jsonEncode({
      'data': {'accessToken': access, 'userId': '42'},
    });
    final credential = XunleiWebCredential.parse(raw);
    expect(credential['accessToken'], access);
    expect(credential['userId'], '42');
  });

  test('外层是 JSON 字符串时先还原', () {
    final raw = jsonEncode(jsonEncode({'access_token': access}));
    expect(XunleiWebCredential.parse(raw)['accessToken'], access);
  });

  test('裸 token 直接可用', () {
    expect(XunleiWebCredential.parse(access)['accessToken'], access);
  });

  test('中间态 token（太短/非法字符）判失败', () {
    expect(XunleiWebCredential.parse('{"access_token":"short"}'), isEmpty);
    expect(
      XunleiWebCredential.parse('{"access_token":"has space in token here"}'),
      isEmpty,
    );
    expect(XunleiWebCredential.parse('not a json at all'), isEmpty);
    expect(XunleiWebCredential.parse(''), isEmpty);
  });

  test('只有 refresh_token 也算登录态', () {
    final credential = XunleiWebCredential.parse(
      jsonEncode({'refresh_token': refresh}),
    );
    expect(credential['accessToken'], isNull);
    expect(credential['refreshToken'], refresh);
  });
}
