/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/history/parse_history_repository.dart';
import 'package:yunx/data/network/share_platform.dart';
import 'package:yunx/data/network/video/video_link_parser.dart';
import 'package:yunx/data/network/video/video_models.dart';
import 'package:yunx/data/network/video/video_platform.dart';

VideoParseResult _video({
  String title = '测试作品',
  String url = 'https://www.bilibili.com/video/BV1xx411c7mD',
}) {
  return VideoParseResult(
    platform: VideoPlatform.bilibili,
    title: title,
    author: '测试作者',
    authorId: '12345',
    cover: 'https://example.com/cover.jpg',
    text: '作品文案',
    url: url,
    medias: const [
      VideoMedia(
        url: 'https://cdn.example.com/v.mp4',
        kind: VideoMediaKind.video,
      ),
      VideoMedia(
        url: 'https://cdn.example.com/i.jpg',
        kind: VideoMediaKind.image,
      ),
    ],
  );
}

void main() {
  late AppDatabase db;
  late ParseHistoryRepository repository;

  setUp(() {
    db = AppDatabase.memory();
    repository = ParseHistoryRepository(db);
  });

  tearDown(() => db.close());

  test('视频与网盘分享写入历史，并按最新时间排序', () async {
    final detected = VideoLinkParser.parse(
      'https://www.bilibili.com/video/BV1xx411c7mD',
    )!;
    await repository.recordVideo(result: _video(), detected: detected);
    await repository.recordShare(
      platform: SharePlatform.quark,
      shareId: 'share-1',
      title: '分享标题',
      link: 'https://pan.quark.cn/s/abc',
      pwd: 'a1B2',
      fileCount: 3,
    );

    final all = await repository.all();
    expect(all, hasLength(2));
    expect(all.first.kind, ParseHistoryKind.share);
    expect(all.first.title, '分享标题');
    expect(all.first.pwd, 'a1B2');
    expect(all.first.detail, '3 项文件');
    expect(all.last.kind, ParseHistoryKind.video);
    expect(all.last.title, '测试作品');
    expect(all.last.author, '测试作者 @12345');
    expect(all.last.detail, '1 个视频 · 1 张图片');
    expect(await repository.all(kind: ParseHistoryKind.video), hasLength(1));
  });

  test('同一作品 / 分享再次解析时合并更新而不重复', () async {
    final detected = VideoLinkParser.parse(
      'https://www.bilibili.com/video/BV1xx411c7mD',
    )!;
    await repository.recordVideo(result: _video(), detected: detected);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await repository.recordVideo(
      result: _video(title: '更新后的标题'),
      detected: detected,
    );

    var all = await repository.all();
    expect(all, hasLength(1));
    expect(all.single.title, '更新后的标题');
    expect(all.single.cover, 'https://example.com/cover.jpg');

    await repository.recordShare(
      platform: SharePlatform.quark,
      shareId: 'share-1',
      title: '旧标题',
      link: 'https://pan.quark.cn/s/abc',
      pwd: 'a1B2',
    );
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await repository.recordShare(
      platform: SharePlatform.quark,
      shareId: 'share-1',
      title: '新标题',
      link: 'https://pan.quark.cn/s/abc',
      fileCount: 8,
    );

    all = await repository.all();
    expect(all, hasLength(2));
    final share = all.firstWhere(
      (entry) => entry.kind == ParseHistoryKind.share,
    );
    expect(share.title, '新标题');
    expect(share.pwd, 'a1B2', reason: '再次解析没有填提取码时保留原值');
    expect(share.detail, '8 项文件');
  });

  test('删除单条和清空历史', () async {
    final detected = VideoLinkParser.parse(
      'https://www.bilibili.com/video/BV1xx411c7mD',
    )!;
    await repository.recordVideo(result: _video(), detected: detected);
    await repository.recordShare(
      platform: SharePlatform.quark,
      shareId: 'share-1',
      title: '分享标题',
      link: 'https://pan.quark.cn/s/abc',
    );

    var all = await repository.all();
    await repository.delete(all.first.id);
    all = await repository.all();
    expect(all, hasLength(1));

    await repository.clear();
    expect(await repository.all(), isEmpty);
  });
}
