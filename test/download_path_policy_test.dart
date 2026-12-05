/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/download/download_path_policy.dart';

void main() {
  test('相对路径保持目录结构', () {
    final path = DownloadPathPolicy.splitRelative('相册/2024/a.jpg');
    expect(path.directory, '相册/2024');
    expect(path.fileName, 'a.jpg');
    expect(path.relativePath, '相册/2024/a.jpg');
  });

  test('绝对路径与目录穿越退化为单文件名', () {
    final absolute = DownloadPathPolicy.splitRelative('/etc/passwd');
    expect(absolute.directory, isEmpty);
    expect(absolute.fileName, 'passwd');

    final traversal = DownloadPathPolicy.splitRelative('../../a.apk');
    expect(traversal.directory, isEmpty);
    expect(traversal.fileName, 'a.apk');
    expect(traversal.relativePath, isNot(contains('..')));
  });

  test('尾部斜杠保留目录并给文件名兜底', () {
    final path = DownloadPathPolicy.splitRelative('相册/子目录/');
    expect(path.directory, '相册/子目录');
    expect(path.fileName, '下载文件');
  });

  test('非法字符逐段清洗', () {
    final path = DownloadPathPolicy.splitRelative('a:b/2024*01/c?.txt');
    expect(path.directory, 'a_b/2024_01');
    expect(path.fileName, 'c_.txt');
  });

  test('超长文件名保留扩展名', () {
    final name = '${'a' * 200}.mp4';
    final path = DownloadPathPolicy.splitRelative(name);
    expect(path.fileName.length, DownloadPathPolicy.maxNameLength);
    expect(path.fileName.endsWith('.mp4'), isTrue);
  });

  test('目录深度有上限', () {
    final segments = [for (var i = 0; i < 40; i++) 'd$i'];
    final path = DownloadPathPolicy.splitRelative(
      '${segments.join('/')}/a.txt',
    );
    expect(path.directory.split('/').length, DownloadPathPolicy.maxDepth);
    expect(path.fileName, 'a.txt');
  });
}
