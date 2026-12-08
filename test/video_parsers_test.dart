/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/network/video/acfun_parser.dart';
import 'package:yunx/data/network/video/bilibili_parser.dart';
import 'package:yunx/data/network/video/douyin_parser.dart';
import 'package:yunx/data/network/video/kuaishou_parser.dart';
import 'package:yunx/data/network/video/pixiv_parser.dart';
import 'package:yunx/data/network/video/video_http.dart';
import 'package:yunx/data/network/video/video_link_parser.dart';
import 'package:yunx/data/network/video/video_models.dart';
import 'package:yunx/data/network/video/video_platform.dart';
import 'package:yunx/data/network/video/weibo_parser.dart';
import 'package:yunx/data/network/video/xhs_parser.dart';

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

ResponseBody _json(
  Object payload, {
  int status = 200,
  Map<String, List<String>> headers = const {},
}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...headers,
    },
  );
}

ResponseBody _text(
  String body, {
  int status = 200,
  Map<String, List<String>> headers = const {},
  String contentType = 'text/html; charset=utf-8',
}) {
  return ResponseBody.fromString(
    body,
    status,
    headers: {
      Headers.contentTypeHeader: [contentType],
      ...headers,
    },
  );
}

DetectedVideoLink _link(String text) {
  final parsed = VideoLinkParser.parse(text);
  expect(parsed, isNotNull, reason: text);
  return parsed!;
}

void main() {
  test('哔哩哔哩按 view + playurl 取 durl，并带 Referer', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path.endsWith('/x/web-interface/view')) {
        expect(options.uri.queryParameters['bvid'], 'BV1xx411c7mD');
        return _json({
          'code': 0,
          'data': {
            'bvid': 'BV1xx411c7mD',
            'title': '测试视频',
            'desc': '简介',
            'pubdate': 1700000000,
            'pic': '//i0.hdslb.com/cover.jpg',
            'owner': {
              'mid': 12345,
              'name': 'UP 主',
              'face': 'https://i0.hdslb.com/face.jpg',
            },
            'pages': [
              {'cid': 987654},
            ],
          },
        });
      }
      if (options.uri.path.endsWith('/x/player/playurl')) {
        expect(options.uri.queryParameters['fnval'], '1');
        expect(options.uri.queryParameters['platform'], 'html5');
        return _json({
          'code': 0,
          'data': {
            'quality': 80,
            'durl': [
              {'url': '//upos-sz.bilivideo.com/video.mp4', 'size': 1024},
            ],
          },
        });
      }
      return _text('not found', status: 404);
    });
    final parser = BilibiliParser(http: VideoHttp(dio: _dioWith(adapter)));

    final result = await parser.parse(
      _link('https://www.bilibili.com/video/BV1xx411c7mD'),
      'SESSDATA=abc',
    );

    expect(result.title, '测试视频');
    expect(result.author, 'UP 主');
    expect(result.authorId, '12345');
    expect(result.cover, 'https://i0.hdslb.com/cover.jpg');
    expect(result.medias.single.url, 'https://upos-sz.bilivideo.com/video.mp4');
    expect(result.medias.single.quality, '1080P');
    expect(
      result.medias.single.headers['Referer'],
      'https://www.bilibili.com/',
    );
    expect(result.medias.single.headers['Cookie'], 'SESSDATA=abc');
  });

  test('AcFun 解析两层转义的 videoInfo 并取第 4 档 m3u8', () async {
    final play = {
      'adaptationSet': [
        {
          'representation': [
            for (var i = 0; i < 5; i++)
              {'url': 'https://cdn.example.com/$i.m3u8'},
          ],
        },
      ],
    };
    final info = {
      'title': 'AcFun 视频',
      'description': '描述',
      'coverUrl': 'https://cdn.example.com/cover.jpg',
      'createTime': '2024-12-1',
      'user': {'id': '42', 'name': 'UP'},
      'currentVideoInfo': {'ksPlayJson': jsonEncode(play)},
    };
    final html =
        '<script>window.videoInfo = ${jsonEncode(info).replaceAll('"', r'\"')}</script>';
    final adapter = _FakeAdapter((options) => _text(html));
    final parser = AcFunParser(http: VideoHttp(dio: _dioWith(adapter)));

    final result = await parser.parse(
      _link('https://www.acfun.cn/v/ac44332211'),
      '',
    );

    expect(result.title, 'AcFun 视频');
    expect(result.authorId, '42');
    expect(result.medias.single.isHls, isTrue);
    expect(result.medias.single.url, 'https://cdn.example.com/3.m3u8');
    expect(result.medias.single.fileName, 'AcFun 视频.mp4');
  });

  test('快手跟随入口页重定向并从 INIT_STATE 取视频与图集', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/AbCdEf') {
        return ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['https://v.m.chenzhongtech.com/fw/photo/3xabc'],
          },
        );
      }
      if (options.uri.path == '/fw/photo/3xabc') {
        expect(options.headers['User-Agent'], VideoHttp.uaIphone);
        return _text(
          '<script>window.INIT_STATE = '
          '${jsonEncode({
            '3xabc': {
              'photo': {
                'caption': '快手作品',
                'userName': '作者\u3164',
                'userId': '777',
                'timestamp': 1700000000000,
                'mainMvUrls': [
                  {'url': 'https://v.kuaishou.com/video.mp4'},
                ],
                'coverUrls': [
                  {'url': 'https://v.kuaishou.com/cover.jpg'},
                ],
                'headUrl': 'https://v.kuaishou.com/avatar.jpg',
                'ext_params': {
                  'atlas': {
                    'cdnList': [
                      {'cdn': 'p1.a.yximgs.com'},
                    ],
                    'list': ['a.jpg', 'b.jpg'],
                  },
                },
              },
            },
          })}</script>',
        );
      }
      return _text('not found', status: 404);
    });
    final parser = KuaishouParser(http: VideoHttp(dio: _dioWith(adapter)));

    final result = await parser.parse(
      _link('https://v.kuaishou.com/AbCdEf'),
      '',
    );

    expect(result.title, '快手作品');
    expect(result.author, '作者');
    expect(result.authorId, '777');
    expect(result.timestampSeconds, 1700000000);
    expect(result.medias.length, 3);
    expect(result.medias.first.kind, VideoMediaKind.video);
    expect(result.medias[1].url, 'https://p1.a.yximgs.com/a.jpg');
  });

  test('微博 status 解析视频、九宫格原图与动图标记', () async {
    final adapter = _FakeAdapter((options) {
      if (options.method == 'HEAD') {
        final path = options.uri.path;
        final size = path.contains('/orj1080/') ? 3000 : 1000;
        return ResponseBody.fromString(
          '',
          200,
          headers: {
            Headers.contentTypeHeader: ['image/jpeg'],
            Headers.contentLengthHeader: ['$size'],
          },
        );
      }
      if (options.uri.path.endsWith('/statuses/show')) {
        expect(options.followRedirects, isFalse);
        expect(options.headers['x-requested-with'], 'XMLHttpRequest');
        return _json({
          'data': {
            'bid': 'P5kWdcfDe',
            'created_at': 'Thu Oct 02 14:39:33 +0800 2025',
            'text': '正文<br />第二行<a href="#">链接</a>',
            'user': {
              'id': 10086,
              'screen_name': '微博作者',
              'profile_image_url': 'https://tva1.sinaimg.cn/avatar.jpg',
            },
            'page_info': {
              'title': '微博视频',
              'page_pic': {'url': '//ww1.sinaimg.cn/cover.jpg'},
              'urls': {'mp4_720p_mp4': '//f.video.weibocdn.com/video.mp4'},
            },
            'pics': [
              {
                'large': {'url': 'https://wx1.sinaimg.cn/large/pid1.jpg'},
                'videoSrc': 'https://video.weibo.com/media/play/live.mov',
              },
              {'url': 'https://wx1.sinaimg.cn/thumbnail/pid2.jpg'},
            ],
          },
        });
      }
      return _text('not found', status: 404);
    });
    final parser = WeiboParser(http: VideoHttp(dio: _dioWith(adapter)));

    final result = await parser.parse(
      _link('https://m.weibo.cn/status/P5kWdcfDe'),
      '',
    );

    expect(result.title, '微博视频');
    expect(result.author, '微博作者');
    expect(result.authorId, '10086');
    expect(result.medias.first.kind, VideoMediaKind.video);
    expect(result.medias.first.url, 'https://f.video.weibocdn.com/video.mp4');
    expect(result.medias[1].kind, VideoMediaKind.image);
    expect(result.medias[1].url, contains('/orj1080/'));
    expect(result.medias[1].quality, '动图');
    expect(result.medias[1].motionUrl, isNotEmpty);
    expect(result.text, contains('正文\n第二行链接'));
  });

  test('小红书 explore 解析视频流并带 H.264 清晰度', () async {
    final adapter = _FakeAdapter((options) {
      if (options.method == 'HEAD') {
        return ResponseBody.fromString(
          '',
          200,
          headers: {
            Headers.contentTypeHeader: ['image/jpeg'],
            Headers.contentLengthHeader: ['2000'],
          },
        );
      }
      if (options.uri.path.startsWith('/explore/')) {
        return _text(
          '<script>window.__INITIAL_STATE__ = '
          '${jsonEncode({
            'note': {
              'noteDetailMap': {
                '65a1b2c3d4e5f67890123456': {
                  'note': {
                    'title': '小红书笔记',
                    'desc': '正文',
                    'time': 1700000000000,
                    'user': {'userId': '5f1234567890abcdef123456', 'nickname': '小红薯', 'avatar': 'https://sns-avatar.xhscdn.com/a.jpg'},
                    'imageList': [
                      {'urlDefault': 'https://sns-webpic-qc.xhscdn.com/202501/abc/'
                          'notes_pre_post/img1!nd_dft_wlteh_webp_3'},
                    ],
                    'video': {
                      'media': {
                        'stream': {
                          'h264': [
                            {'masterUrl': 'http://sns-video.xhscdn.com/v.mp4'},
                          ],
                        },
                      },
                    },
                  },
                },
              },
            },
          }).replaceAll('"undefined"', 'undefined')}</script>',
        );
      }
      return _text('not found', status: 404);
    });
    final parser = XhsParser(http: VideoHttp(dio: _dioWith(adapter)));

    final result = await parser.parse(
      _link(
        'https://www.xiaohongshu.com/explore/65a1b2c3d4e5f67890123456'
        '?xsec_token=TOKEN',
      ),
      'web_session=abc',
    );

    expect(result.title, '小红书笔记');
    expect(result.authorId, '5f1234567890abcdef123456');
    expect(result.medias.single.kind, VideoMediaKind.video);
    expect(result.medias.single.quality, 'H.264');
    expect(result.medias.single.url, 'http://sns-video.xhscdn.com/v.mp4');
  });

  test('小红书图集换算去水印原图，404 时回退并给出提示', () async {
    var headCalls = 0;
    final adapter = _FakeAdapter((options) {
      if (options.method == 'HEAD') {
        headCalls++;
        final missing = headCalls == 1;
        return ResponseBody.fromString(
          '',
          missing ? 404 : 200,
          headers: {
            Headers.contentTypeHeader: ['image/jpeg'],
            Headers.contentLengthHeader: ['2000'],
          },
        );
      }
      if (options.uri.path.startsWith('/explore/')) {
        return _text(
          '<script>window.__INITIAL_STATE__ = '
          '${jsonEncode({
            'note': {
              'noteDetailMap': {
                '65a1b2c3d4e5f67890123456': {
                  'note': {
                    'title': '图集',
                    'desc': '',
                    'time': 0,
                    'user': {'nickname': '作者'},
                    'imageList': [
                      {'urlDefault': 'https://sns-webpic-qc.xhscdn.com/202501/abc/'
                          'notes_pre_post/img1!nd_dft_wlteh_webp_3'},
                      {'urlDefault': 'https://sns-webpic-qc.xhscdn.com/202501/def/'
                          'notes_pre_post/img2!nd_dft_wlteh_webp_3'},
                    ],
                  },
                },
              },
            },
          })}</script>',
        );
      }
      return _text('not found', status: 404);
    });
    final parser = XhsParser(http: VideoHttp(dio: _dioWith(adapter)));

    final result = await parser.parse(
      _link('https://www.xiaohongshu.com/explore/65a1b2c3d4e5f67890123456'),
      'web_session=abc',
    );

    expect(result.medias.length, 2);
    expect(
      result.medias[1].url,
      'https://sns-img-bd.xhscdn.com/notes_pre_post/img2',
    );
    // 第一张去水印原图 404，回退成原始带规格地址。
    expect(result.medias[0].url, contains('sns-webpic-qc.xhscdn.com'));
    expect(result.notice, contains('1 张图片'));
  });

  test('Pixiv 优先 illustTitle，按 pages 产出每页原图', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path.endsWith('/ajax/illust/12345678')) {
        return _json({
          'error': false,
          'body': {
            'illustType': 0,
            'illustTitle': '作品标题',
            'title': '占位标题',
            'userName': '画师',
            'userId': '54321',
            'description': '说明',
            'createDate': '2024-01-01T12:00:00+09:00',
            'urls': {'original': 'https://i.pximg.net/img-original/img/0.jpg'},
          },
        });
      }
      if (options.uri.path.endsWith('/ajax/illust/12345678/pages')) {
        return _json({
          'error': false,
          'body': [
            {
              'urls': {
                'original': 'https://i.pximg.net/img-original/img/0.png',
              },
            },
            {
              'urls': {
                'original': 'https://i.pximg.net/img-original/img/1.jpg',
              },
            },
          ],
        });
      }
      return _text('not found', status: 404);
    });
    final parser = PixivParser(http: VideoHttp(dio: _dioWith(adapter)));

    final result = await parser.parse(
      _link('https://www.pixiv.net/artworks/12345678'),
      'PHPSESSID=abc',
    );

    expect(result.title, '作品标题');
    expect(result.authorId, '54321');
    expect(result.medias.length, 2);
    expect(result.medias.first.fileName, '作品标题_1.png');
    expect(result.medias.first.headers['Referer'], 'https://www.pixiv.net/');
  });

  test('抖音 HTTP 兜底：注册 ttwid、解析 ROUTER_DATA 并探测最高码率', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path.endsWith('/ttwid/union/register/')) {
        expect(options.method, 'POST');
        expect(options.headers['Referer'], 'https://www.iesdouyin.com/');
        return _json(
          {'redirect_url': ''},
          headers: {
            'set-cookie': ['ttwid=tt123; Path=/; HttpOnly'],
          },
        );
      }
      if (options.uri.path == '/share/video/7412345678901234567/') {
        expect(options.headers['Cookie'], contains('tt123'));
        expect(options.headers['User-Agent'], VideoHttp.uaIphone);
        final router = {
          'loaderData': {
            'video_(id)/page': {
              'videoInfoRes': {
                'item_list': [
                  {
                    'desc': '抖音作品',
                    'create_time': 1700000000,
                    'author': {
                      'uid': '888',
                      'nickname': '抖音作者',
                      'avatar_thumb': {
                        'url_list': ['https://p3.douyinpic.com/avatar.jpg'],
                      },
                    },
                    'video': {
                      'cover': {
                        'url_list': ['https://p3.douyinpic.com/cover.jpg'],
                      },
                      'play_addr': {
                        'uri': 'v0200fg10000abc',
                        'url_list': [
                          'https://aweme.snssdk.com/aweme/v1/play/?video_id=v0200fg10000abc',
                        ],
                      },
                    },
                  },
                ],
              },
            },
          },
        };
        return _text(
          '<script>window._ROUTER_DATA = ${jsonEncode(router)}</script>',
        );
      }
      if (options.uri.path.endsWith('/aweme/v1/play/')) {
        return ResponseBody.fromString(
          '',
          206,
          headers: {
            'Content-Range': ['bytes 0-1/123456'],
          },
        );
      }
      return _text('not found', status: 404);
    });
    final parser = DouyinParser(http: VideoHttp(dio: _dioWith(adapter)));

    final result = await parser.parse(
      _link('https://www.douyin.com/video/7412345678901234567'),
      '',
    );

    expect(result.title, '抖音作品');
    expect(result.authorId, '888');
    expect(result.medias.single.kind, VideoMediaKind.video);
    expect(result.medias.single.size, 123456);
    expect(result.medias.single.headers['Referer'], contains('iesdouyin'));
  });

  test('哔哩哔哩与 Pixiv 的登录态校验按行为判断', () async {
    final biliAdapter = _FakeAdapter((options) {
      if (options.uri.path.endsWith('/x/web-interface/nav')) {
        return _json({
          'code': 0,
          'data': {'isLogin': true, 'uname': 'B站用户'},
        });
      }
      return _text('not found', status: 404);
    });
    final bili = BilibiliParser(http: VideoHttp(dio: _dioWith(biliAdapter)));
    expect(await bili.validateCookie('SESSDATA=ok'), 'B站用户');
    expect(await bili.validateCookie(''), isNull);

    final pixivAdapter = _FakeAdapter((options) {
      return ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': ['http://www.pixiv.net/?return_to=%2Fdashboard%2Fworks'],
        },
      );
    });
    final pixiv = PixivParser(http: VideoHttp(dio: _dioWith(pixivAdapter)));
    expect(await pixiv.validateCookie('PHPSESSID=guest'), isNull);
  });

  test('平台不支持 / 风控 / 不存在会抛出对应异常', () async {
    final adapter = _FakeAdapter((options) => _text('Blocked', status: 403));
    final parser = XhsParser(http: VideoHttp(dio: _dioWith(adapter)));
    await expectLater(
      parser.parse(
        _link('https://www.xiaohongshu.com/explore/65a1b2c3d4e5f67890123456'),
        '',
      ),
      throwsA(
        isA<VideoParseException>().having(
          (error) => error.kind,
          'kind',
          VideoParseErrorKind.blocked,
        ),
      ),
    );
  });
  test('平台枚举与原版 id 一致', () {
    expect(VideoPlatform.fromId('bilibili'), VideoPlatform.bilibili);
    expect(VideoPlatform.bilibili.accountPlatform, 'video:bilibili');
    expect(VideoPlatform.accountOrder.first, VideoPlatform.douyin);
    expect(VideoPlatform.accountOrder.last, VideoPlatform.pixiv);
  });
}
