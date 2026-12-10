/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/features/preview/preview_kind.dart';

void main() {
  test('可预览类型：图片/文本/视频/音频，大小写不敏感', () {
    expect(PreviewRules.kindOf('a.JPG'), PreviewKind.image);
    expect(PreviewRules.kindOf('说明.md'), PreviewKind.text);
    expect(PreviewRules.kindOf('电影.MP4'), PreviewKind.video);
    expect(PreviewRules.kindOf('短片.M4V'), PreviewKind.video);
    expect(PreviewRules.kindOf('手机.3GP'), PreviewKind.video);
    expect(PreviewRules.kindOf('歌.flac'), PreviewKind.audio);
    expect(PreviewRules.kindOf('安装包.apk'), isNull);
    expect(PreviewRules.canPreview('压缩包.zip'), isFalse);
  });
}
