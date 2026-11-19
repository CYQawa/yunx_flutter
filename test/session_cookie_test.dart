/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/network/session_cookie.dart';

void main() {
  test('只合并 __puus / __pus，保留其他 Cookie 与顺序', () {
    final merged = mergeSessionCookies(
      'uid=1; __pus=OLD; foo=bar; __puus=OLD2',
      [
        '__puus=NEW2; Path=/; HttpOnly',
        'other=skip; Path=/',
        '__pus=NEW; Path=/',
      ],
    );
    expect(merged, 'uid=1; __pus=NEW; foo=bar; __puus=NEW2');
  });

  test('缺少 __puus 时追加，不重复', () {
    expect(
      mergeSessionCookies('__pus=a', ['__puus=b']),
      '__pus=a; __puus=b',
    );
    expect(
      mergeSessionCookies('__pus=a; __puus=b', ['__puus=c']),
      '__pus=a; __puus=c',
    );
  });

  test('刷新前剥离 __puus，保留 __pus', () {
    expect(withoutPuus('__pus=a; __puus=b; x=y'), '__pus=a; x=y');
  });
}
