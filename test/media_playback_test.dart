/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/app/theme/app_theme.dart';
import 'package:yunx/data/network/video/video_models.dart';
import 'package:yunx/data/network/video/video_platform.dart';
import 'package:yunx/features/player/media_playback_controller.dart';
import 'package:yunx/features/player/media_playback_source.dart';
import 'package:yunx/features/player/media_player_view.dart';
import 'package:yunx/features/player/player_chrome.dart';
import 'package:yunx/features/resolve/video_result_page.dart';

const _videoSource = MediaPlaybackSource(
  url: 'https://cdn.example.com/video.mp4',
  kind: MediaPlaybackKind.video,
  title: '测试视频',
  subtitle: '1080P',
  headers: {'Referer': 'https://example.com/'},
);

const _audioSource = MediaPlaybackSource(
  url: 'https://cdn.example.com/song.mp3',
  kind: MediaPlaybackKind.audio,
  title: '测试音频',
);

class _FakeController extends MediaPlaybackController {
  _FakeController(this.source, {MediaPlaybackState? state})
    : _state = state ?? const MediaPlaybackState(opening: false, ready: true);

  @override
  final MediaPlaybackSource source;

  MediaPlaybackState _state;
  int openCalls = 0;
  int playOrPauseCalls = 0;
  int retryCalls = 0;
  int videoSurfaceCalls = 0;
  bool? lastAutoPlay;
  final List<Duration> seeks = [];
  double? lastVolume;
  double? lastRate;
  String? surfaceMarker;

  @override
  MediaPlaybackState get state => _state;

  void setStateForTest(MediaPlaybackState next) {
    _state = next;
    notifyListeners();
  }

  @override
  Future<void> open({bool autoPlay = true}) async {
    openCalls++;
    lastAutoPlay = autoPlay;
    _state = _state.copyWith(
      opening: false,
      ready: true,
      playing: autoPlay,
      clearError: true,
    );
    notifyListeners();
  }

  @override
  Future<void> retry() async {
    retryCalls++;
    _state = _state.copyWith(clearError: true, opening: false, ready: true);
    notifyListeners();
  }

  @override
  Future<void> play() async {
    _state = _state.copyWith(playing: true);
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    _state = _state.copyWith(playing: false);
    notifyListeners();
  }

  @override
  Future<void> playOrPause() async {
    playOrPauseCalls++;
    if (_state.playing) {
      await pause();
    } else {
      await play();
    }
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    _state = _state.copyWith(position: position);
    notifyListeners();
  }

  @override
  Future<void> seekBy(Duration delta) => seek(_state.position + delta);

  @override
  Future<void> setVolume(double volume) async {
    lastVolume = volume;
    _state = _state.copyWith(volume: volume);
    notifyListeners();
  }

  @override
  Future<void> setRate(double rate) async {
    lastRate = rate;
    _state = _state.copyWith(rate: rate);
    notifyListeners();
  }

  @override
  Future<void> stop() async {}

  @override
  Widget buildVideoSurface(Widget controls) {
    videoSurfaceCalls++;
    surfaceMarker = 'fake-video-surface';
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(
          key: ValueKey('fake-video-surface'),
          color: Colors.black,
        ),
        controls,
      ],
    );
  }
}

class _FakeFullscreen implements MediaFullscreenController {
  _FakeFullscreen({this.active = false});

  bool active;
  int toggles = 0;

  @override
  bool get isFullscreen => active;

  @override
  Future<void> toggle() async {
    toggles++;
    active = !active;
  }
}

Widget _wrap(Widget child, {MediaFullscreenController? fullscreen}) {
  final content = fullscreen == null
      ? child
      : MediaFullscreenScope(controller: fullscreen, child: child);
  return MaterialApp(
    theme: buildTheme(brightness: Brightness.light),
    home: Scaffold(backgroundColor: Colors.black, body: content),
  );
}

void main() {
  test('媒体请求头补默认 UA，且不修改原 Map', () {
    final original = {'Referer': 'https://example.com/', 'Cookie': 'a=b'};
    final normalized = normalizeMediaHeaders(original);
    expect(normalized['Referer'], 'https://example.com/');
    expect(normalized['Cookie'], 'a=b');
    expect(normalized['User-Agent'], contains('Chrome'));
    expect(original.containsKey('User-Agent'), isFalse);

    final withUa = normalizeMediaHeaders({
      'user-agent': 'custom',
      'Empty': '  ',
    });
    expect(withUa['user-agent'], 'custom');
    expect(withUa.containsKey('Empty'), isFalse);
  });

  test('播放时长与错误文案', () {
    expect(formatPlaybackDuration(const Duration(seconds: 5)), '0:05');
    expect(
      formatPlaybackDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
    expect(mediaPlaybackErrorMessage('HTTP 403 Forbidden'), contains('拒绝'));
    expect(mediaPlaybackErrorMessage('unsupported codec'), contains('编码'));
    expect(mediaPlaybackErrorMessage('boom'), contains('播放失败'));
    expect(
      sanitizePlaybackError('https://a.example/x?token=secret failed'),
      isNot(contains('token=secret')),
    );
  });

  test('VideoMedia 转播放器来源', () {
    final result = VideoParseResult(
      platform: VideoPlatform.bilibili,
      title: '作品',
      cover: 'http://cover.example/a.jpg',
      medias: const [
        VideoMedia(
          url: 'https://cdn.example.com/v.mp4',
          kind: VideoMediaKind.video,
          fileName: '正片.mp4',
          quality: '1080P',
          size: 1024,
          headers: {'Referer': 'https://www.bilibili.com/'},
        ),
      ],
    );
    final source = buildVideoPlaybackSource(result, result.medias.single);
    expect(source.kind, MediaPlaybackKind.video);
    expect(source.title, '正片.mp4');
    expect(source.subtitle, contains('1080P'));
    expect(source.artworkUrl, startsWith('https://'));
    expect(source.headers['Referer'], contains('bilibili'));
  });

  testWidgets('PlayerChrome 播放、seek、音量、倍速与全屏', (tester) async {
    final controller = _FakeController(
      _videoSource,
      state: const MediaPlaybackState(
        opening: false,
        ready: true,
        duration: Duration(minutes: 2),
      ),
    );
    final fullscreen = _FakeFullscreen();
    await tester.pumpWidget(
      _wrap(
        PlayerChrome(
          controller: controller,
          source: _videoSource,
          enableShortcuts: false,
        ),
        fullscreen: fullscreen,
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('media-play-pause')));
    await tester.pump();
    expect(controller.playOrPauseCalls, 1);
    expect(controller.state.playing, isTrue);

    final seekRect = tester.getRect(
      find.byKey(const ValueKey('media-seek-bar')),
    );
    await tester.tapAt(
      Offset(seekRect.left + seekRect.width * 0.5, seekRect.center.dy),
    );
    await tester.pump();
    expect(controller.seeks, isNotEmpty);

    await tester.tap(find.byTooltip('静音'));
    await tester.pump();
    expect(controller.lastVolume, 0);

    await tester.tap(find.text('1x'));
    await tester.pumpAndSettle();
    expect(find.text('1.5x 倍速'), findsOneWidget);
    await tester.tap(find.text('1.5x 倍速'));
    await tester.pumpAndSettle();
    expect(controller.lastRate, 1.5);

    controller.setStateForTest(controller.state.copyWith(playing: false));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('media-fullscreen')));
    await tester.pump();
    expect(fullscreen.toggles, 1);
  });

  testWidgets('PlayerChrome 全屏标题与错误重试', (tester) async {
    final controller = _FakeController(
      _videoSource,
      state: const MediaPlaybackState(
        opening: false,
        ready: true,
        error: '平台拒绝了播放请求，直链可能已过期',
      ),
    );
    final fullscreen = _FakeFullscreen(active: true);
    await tester.pumpWidget(
      _wrap(
        PlayerChrome(
          controller: controller,
          source: _videoSource,
          enableShortcuts: false,
        ),
        fullscreen: fullscreen,
      ),
    );
    await tester.pump();

    expect(find.text('测试视频'), findsOneWidget);
    expect(find.textContaining('直链可能已过期'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(controller.retryCalls, 1);
  });

  testWidgets('MediaPlayerView 视频走 controller 表面，音频不创建视频表面', (tester) async {
    final videoController = _FakeController(_videoSource);
    await tester.pumpWidget(
      _wrap(MediaPlayerView(source: _videoSource, controller: videoController)),
    );
    await tester.pump();
    await tester.pump();
    expect(videoController.openCalls, 1);
    expect(videoController.lastAutoPlay, isTrue);
    expect(videoController.videoSurfaceCalls, greaterThanOrEqualTo(1));
    expect(find.byKey(const ValueKey('fake-video-surface')), findsOneWidget);

    final audioController = _FakeController(_audioSource);
    await tester.pumpWidget(
      _wrap(MediaPlayerView(source: _audioSource, controller: audioController)),
    );
    await tester.pump();
    await tester.pump();
    expect(audioController.openCalls, 1);
    expect(audioController.videoSurfaceCalls, 0);
    expect(find.byIcon(Icons.audiotrack_rounded), findsOneWidget);
  });

  testWidgets('空直链显示错误且不初始化播放器', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const MediaPlayerView(
          source: MediaPlaybackSource(url: '', kind: MediaPlaybackKind.video),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('没有可播放的直链'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
  });
}
