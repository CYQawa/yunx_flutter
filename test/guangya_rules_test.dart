/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/network/guangya_api.dart';

void main() {
  group('账号规范化（对齐 GuangYaApi.normalizeAccount）', () {
    test('11 位手机号补 +86 前缀', () {
      expect(GuangYaApi.normalizeAccount('13800138000'), '+86 13800138000');
    });

    test('带 +86 前缀时去掉多余空格', () {
      expect(GuangYaApi.normalizeAccount('+8613800138000'), '+86 13800138000');
      expect(GuangYaApi.normalizeAccount('+86 13800138000'), '+86 13800138000');
    });

    test('邮箱与用户名保持原样', () {
      expect(GuangYaApi.normalizeAccount('a@b.com'), 'a@b.com');
      expect(GuangYaApi.normalizeAccount('someone'), 'someone');
    });
  });

  group('新用户注册昵称（对齐 GuangYaAccountRepository.smsName）', () {
    test('前 3 位 + **** + 后 4 位', () {
      expect(GuangYaApi.smsName('+86 13800138000'), '138****8000');
      expect(GuangYaApi.smsName('13800138000'), '138****8000');
      expect(GuangYaApi.smsName('+8613800138000'), '138****8000');
    });

    test('不足 11 位用默认昵称', () {
      expect(GuangYaApi.smsName('+86 123456'), '光鸭用户');
    });
  });
}
