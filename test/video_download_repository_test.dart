/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/network/video/video_download.dart';
import 'package:yunx/data/network/video/video_http.dart';
import 'package:yunx/data/network/video/video_link_parser.dart';
import 'package:yunx/data/network/video/video_models.dart';
import 'package:yunx/data/network/video/video_parse_repository.dart';
import 'package:yunx/data/network/video/video_parser.dart';
import 'package:yunx/data/network/video/video_parsers.dart';
import 'package:yunx/data/network/video/video_platform.dart';
import 'package:yunx/data/network/video/video_webview.dart';

class _FakeParser extends VideoParser {
  _FakeParser({this.platform = VideoPlatform.bilibili});

  @override
  final VideoPlatform platform;

  String? lastCookie;
  DetectedVideoLink? lastLink;

  @override
  Future<VideoParseResult> parse(
    DetectedVideoLink link,
    String cookie, {
    VideoWebViewRunner? webView,
  }) async {
    lastCookie = cookie;
    lastLink = link;
    return VideoParseResult(
      platform: platform,
      title: '作品/标题',
      url: link.url,
      medias: const [
        VideoMedia(
          url: 'http://cdn.example.com/video.mp4',
          kind: VideoMediaKind.video,
          fileName: '作品.mp4',
          headers: {'Referer': 'https://www.bilibili.com/'},
        ),
      ],
    );
  }
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Dio _dioWith(_FakeAdapter adapter) {
  final dio = Dio(
    BaseOptions(responseType: ResponseType.plain, validateStatus: (_) => true),
  );
  dio.httpClientAdapter = adapter;
  return dio;
}

void main() {
  test('解析仓库按平台读取主账号 Cookie，并把直链升级为 https', () async {
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    await accounts.upsert(
      id: 'video:bilibili:1',
      platform: 'video:bilibili',
      nickname: '主账号',
      kind: CredentialKind.cookie,
      credential: const {'cookie': 'SESSDATA=primary'},
    );
    await accounts.upsert(
      id: 'video:bilibili:2',
      platform: 'video:bilibili',
      nickname: '副账号',
      kind: CredentialKind.cookie,
      credential: const {'cookie': 'SESSDATA=secondary'},
    );
    await accounts.setPrimary('video:bilibili', 'video:bilibili:1');
    final parser = _FakeParser();
    final repository = VideoParseRepository(
      accounts: accounts,
      parsers: VideoParsers(http: VideoHttp(), parsers: [parser]),
    );

    final result = await repository.parse(
      'https://www.bilibili.com/video/BV1xx411c7mD',
    );

    expect(result, isNotNull);
    expect(parser.lastCookie, 'SESSDATA=primary');
    expect(result!.medias.single.url, 'https://cdn.example.com/video.mp4');
    expect(await repository.accountFor(VideoPlatform.bilibili), isNotNull);
    await database.close();
  });

  test('短链最多跟随 5 跳并重新识别平台', () async {
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    final adapter = _FakeAdapter((options) {
      return ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': ['https://www.bilibili.com/video/BV1xx411c7mD'],
        },
      );
    });
    final parser = _FakeParser();
    final repository = VideoParseRepository(
      accounts: accounts,
      parsers: VideoParsers(http: VideoHttp(), parsers: [parser]),
      http: VideoHttp(dio: _dioWith(adapter)),
    );

    final result = await repository.parse('https://b23.tv/AbC123');

    expect(result, isNotNull);
    expect(result!.url, 'https://b23.tv/AbC123');
    expect(parser.lastLink?.isShortLink, isFalse);
    expect(parser.lastLink?.id, 'BV1xx411c7mD');
    expect(adapter.requests.single.headers['User-Agent'], VideoHttp.uaChrome);
    await database.close();
  });

  test('快手短链展开解析后仍保留用户原始链接', () async {
    final database = AppDatabase.memory();
    final accounts = AccountRepository(database);
    const shortUrl = 'https://v.kuaishou.com/K22NSXQz';
    const expandedUrl =
        'https://kph8gvfz.m.chenzhongtech.com/fw/photo/3xcmy9x75dw5sug';
    final adapter = _FakeAdapter((options) {
      return ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': [expandedUrl],
        },
      );
    });
    final parser = _FakeParser(platform: VideoPlatform.kuaishou);
    final repository = VideoParseRepository(
      accounts: accounts,
      parsers: VideoParsers(http: VideoHttp(), parsers: [parser]),
      http: VideoHttp(dio: _dioWith(adapter)),
    );

    final result = await repository.parse(shortUrl);

    expect(result, isNotNull);
    expect(parser.lastLink?.url, expandedUrl);
    expect(result!.url, shortUrl, reason: '收藏和历史应保存用户粘贴的原始快手短链');
    await database.close();
  });

  test('批量下载给多文件加作品文件夹，单文件不加', () {
    const video = VideoMedia(
      url: 'https://cdn.example.com/v.m3u8',
      kind: VideoMediaKind.video,
      fileName: '视频.mp4',
      isHls: true,
      headers: {'Referer': 'https://example.com/'},
      size: 1234,
    );
    const image = VideoMedia(
      url: 'https://cdn.example.com/i.jpg',
      kind: VideoMediaKind.image,
      fileName: '图片.jpg',
    );
    const single = VideoParseResult(
      platform: VideoPlatform.acfun,
      title: '作品/标题',
      medias: [video],
    );
    final request = buildVideoDownloadRequest(
      result: single,
      media: video,
      batch: true,
    );
    expect(request.fileName, '视频.mp4');
    expect(request.platform, 'video');
    expect(request.isHls, isTrue);
    expect(request.totalSize, 1234);
    expect(request.headers['Referer'], 'https://example.com/');

    const multiple = VideoParseResult(
      platform: VideoPlatform.pixiv,
      title: '作品/标题',
      medias: [video, image],
    );
    final batch = buildVideoDownloadRequests(multiple);
    expect(batch.length, 2);
    expect(batch.first.fileName, '作品_标题/视频.mp4');
    expect(batch.last.fileName, '作品_标题/图片.jpg');

    const untitled = VideoParseResult(
      platform: VideoPlatform.weibo,
      title: '',
      medias: [video, image],
    );
    final untitledBatch = buildVideoDownloadRequests(untitled);
    expect(untitledBatch.first.fileName, '微博/视频.mp4');
    expect(untitledBatch.last.fileName, '微博/图片.jpg');
  });
}
