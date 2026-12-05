/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/network/quark_models.dart';
import 'package:yunx/features/download/batch_download_session.dart';

ShareFile _file(String fid, String name, {bool isDir = false, int size = 0}) {
  return ShareFile(
    fid: fid,
    name: name,
    size: size,
    isDir: isDir,
    fidToken: '',
    updatedAt: '',
  );
}

DownloadLink _link(ShareFile file) {
  return DownloadLink(
    fid: file.fid,
    fileName: file.name,
    url: 'https://example.com/${file.fid}',
    size: file.size,
    cookie: '',
  );
}

void main() {
  test('递归展开文件夹并保持相对路径，失败项继续', () async {
    final root = _file('root', '相册', isDir: true);
    final childDir = _file('sub', '2024', isDir: true);
    final a = _file('a', 'a.jpg', size: 100);
    final b = _file('b', 'b.jpg', size: 200);
    final c = _file('c', 'c.jpg', size: 300);
    final bad = _file('bad', '坏文件.bin', size: 1);
    final paths = <String>[];
    final sizes = <int>[];

    final session = BatchDownloadSession(
      roots: [root],
      listChildren: (folder) async => switch (folder.fid) {
        'root' => [a, childDir, bad],
        'sub' => [b, c],
        _ => const [],
      },
      resolveLink: (file) async {
        if (file.fid == 'bad') throw Exception('直链获取失败');
        return _link(file);
      },
      enqueue: (link, relativePath, totalSize) async {
        paths.add(relativePath);
        sizes.add(totalSize);
      },
    );
    await session.start();
    expect(session.phase, BatchDownloadPhase.completed);
    expect(session.folders, 2);
    expect(session.discovered, 4);
    expect(session.added, 3);
    expect(session.failed, 1);
    expect(paths, ['相册/a.jpg', '相册/2024/b.jpg', '相册/2024/c.jpg']);
    expect(sizes, [100, 200, 300]);
    expect(session.summary, contains('3 个文件'));
    expect(session.summary, contains('1 个失败'));
    expect(
      session.entries.any(
        (entry) =>
            entry.kind == BatchDownloadEntryKind.failed &&
            entry.name == '相册/坏文件.bin' &&
            entry.detail.contains('直链获取失败'),
      ),
      isTrue,
    );
  });

  test('中断后不再展开剩余目录，已加入结果保留', () async {
    final root = _file('root', '大文件夹', isDir: true);
    final first = _file('first', 'first.jpg', size: 1);
    final gate = Completer<List<ShareFile>>();
    var listed = 0;
    final paths = <String>[];

    final session = BatchDownloadSession(
      roots: [root],
      listChildren: (folder) async {
        listed++;
        if (listed == 1) return [first, _file('sub', '子目录', isDir: true)];
        return gate.future;
      },
      resolveLink: (file) async => _link(file),
      enqueue: (link, relativePath, totalSize) async {
        paths.add(relativePath);
      },
    );

    final running = session.start();
    // 等第一个文件入队，且进入第二个目录的读取。
    for (var i = 0; i < 50 && listed < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    session.cancel();
    gate.complete([_file('late', 'late.jpg')]);
    await running;

    expect(session.phase, BatchDownloadPhase.interrupted);
    expect(paths, ['大文件夹/first.jpg']);
    expect(session.added, 1);
    expect(session.summary, contains('已中断'));
  });

  test('超过文件上限时停止继续展开', () async {
    final root = _file('root', '海量目录', isDir: true);
    final children = [
      for (var i = 0; i < 5; i++) _file('f$i', 'f$i.jpg', isDir: false),
    ];
    final session = BatchDownloadSession(
      roots: [root],
      maxFiles: 3,
      listChildren: (_) async => children,
      resolveLink: (file) async => _link(file),
      enqueue: (link, relativePath, totalSize) async {},
    );
    await session.start();

    expect(session.phase, BatchDownloadPhase.interrupted);
    expect(session.added, 3);
    expect(session.current, contains('上限'));
  });
}
