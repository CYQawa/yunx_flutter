/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/network/credential_text.dart';
import 'package:yunx/features/login/web_login_page.dart';

void main() {
  test('123 网页 token 的引号会先解码再去掉', () {
    expect(decodeWebLoginValue('%22abc123%22'), 'abc123');
    expect(decodeWebLoginValue('"abc123"'), 'abc123');
    expect(decodeWebLoginValue('abc123'), 'abc123');
  });

  test('认证值规整不会破坏 URL 编码后的中文', () {
    expect(
      normalizeCredentialValue('%E4%BA%91%E6%9E%90'),
      '%E4%BA%91%E6%9E%90',
    );
    expect(normalizeCredentialValue('"a\\"b"'), 'a"b');
  });
}
