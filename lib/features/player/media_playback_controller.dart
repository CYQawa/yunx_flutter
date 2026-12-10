/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../app/theme/app_theme.dart';
import '../../core/platform.dart';
import '../../data/log/app_log.dart';
import 'media_playback_source.dart';
import 'media_player_bootstrap.dart';

/// 播放器状态快照。
class MediaPlaybackState {
  const MediaPlaybackState({
    this.opening = true,
    this.ready = false,
    this.playing = false,
    this.buffering = false,
    this.completed = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffer = Duration.zero,
    this.volume = 100,
    this.rate = 1,
    this.width = 0,
    this.height = 0,
    this.error,
  });

  final bool opening;
  final bool ready;
  final bool playing;
  final bool buffering;
  final bool completed;
  final Duration position;
  final Duration duration;
  final Duration buffer;
  final double volume;
  final double rate;
  final int width;
  final int height;

  /// 面向用户的错误文案，不是原始异常。
  final String? error;

  bool get hasVideo => width > 0 && height > 0;

  MediaPlaybackState copyWith({
    bool? opening,
    bool? ready,
    bool? playing,
    bool? buffering,
    bool? completed,
    Duration? position,
    Duration? duration,
    Duration? buffer,
    double? volume,
    double? rate,
    int? width,
    int? height,
    String? error,
    bool clearError = false,
  }) {
    return MediaPlaybackState(
      opening: opening ?? this.opening,
      ready: ready ?? this.ready,
      playing: playing ?? this.playing,
      buffering: buffering ?? this.buffering,
      completed: completed ?? this.completed,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      buffer: buffer ?? this.buffer,
      volume: volume ?? this.volume,
      rate: rate ?? this.rate,
      width: width ?? this.width,
      height: height ?? this.height,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// 全屏能力的最小接口，隔离 media_kit 的 [VideoState] 类型。
abstract interface class MediaFullscreenController {
  bool get isFullscreen;
  Future<void> toggle();
}

/// 把全屏能力通过 Widget 树传给自绘控制层。
class MediaFullscreenScope extends InheritedWidget {
  const MediaFullscreenScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final MediaFullscreenController controller;

  static MediaFullscreenController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<MediaFullscreenScope>()
        ?.controller;
  }

  @override
  bool updateShouldNotify(MediaFullscreenScope oldWidget) =>
      !identical(controller, oldWidget.controller);
}

/// 播放器控制器抽象，测试可以完全不初始化 native media_kit。
abstract class MediaPlaybackController extends ChangeNotifier {
  MediaPlaybackSource get source;
  MediaPlaybackState get state;

  Future<void> open({bool autoPlay = true});
  Future<void> retry();
  Future<void> play();
  Future<void> pause();
  Future<void> playOrPause();
  Future<void> seek(Duration position);
  Future<void> seekBy(Duration delta);
  Future<void> setVolume(double volume);
  Future<void> setRate(double rate);
  Future<void> stop();

  /// 视频表面；[controls] 会被挂到 media_kit 的 Video 上，从而在全屏路由里复用。
  Widget buildVideoSurface(Widget controls);
}

/// 同一时间只允许一个播放器出声。
///
/// 结果页内联播放器和全屏页可能同时存在，打开新播放器时暂停其它实例。
abstract final class MediaPlaybackRegistry {
  static final Set<MediaPlaybackController> _active = {};

  static void register(MediaPlaybackController controller) {
    _active.add(controller);
  }

  static void unregister(MediaPlaybackController controller) {
    _active.remove(controller);
  }

  static void pauseOthers(MediaPlaybackController active) {
    for (final controller in _active) {
      if (!identical(controller, active)) {
        unawaited(controller.pause());
      }
    }
  }
}

/// media_kit 的真实实现。
class MediaKitPlaybackController extends MediaPlaybackController {
  factory MediaKitPlaybackController(MediaPlaybackSource source) {
    if (!MediaPlayerBootstrap.ensureInitialized()) {
      throw StateError('媒体播放器组件加载失败');
    }
    return MediaKitPlaybackController._(source);
  }

  MediaKitPlaybackController._(this.source)
    : _player = Player(),
      _state = const MediaPlaybackState() {
    if (source.isVideo) {
      _videoController = VideoController(_player);
    }
    MediaPlaybackRegistry.register(this);
    _bindStreams();
  }

  @override
  final MediaPlaybackSource source;

  final Player _player;
  VideoController? _videoController;
  MediaPlaybackState _state;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  bool _disposed = false;

  @override
  MediaPlaybackState get state => _state;

  void _bindStreams() {
    _subscriptions
      ..add(
        _player.stream.playing.listen((value) {
          _update(
            (state) => state.copyWith(
              playing: value,
              opening: value ? false : state.opening,
              ready: value ? true : state.ready,
            ),
          );
        }),
      )
      ..add(
        _player.stream.position.listen((value) {
          _update((state) => state.copyWith(position: value));
        }),
      )
      ..add(
        _player.stream.duration.listen((value) {
          _update((state) => state.copyWith(duration: value));
        }),
      )
      ..add(
        _player.stream.buffer.listen((value) {
          _update((state) => state.copyWith(buffer: value));
        }),
      )
      ..add(
        _player.stream.buffering.listen((value) {
          _update((state) => state.copyWith(buffering: value));
        }),
      )
      ..add(
        _player.stream.completed.listen((value) {
          _update(
            (state) => state.copyWith(
              completed: value,
              playing: value ? false : state.playing,
            ),
          );
        }),
      )
      ..add(
        _player.stream.volume.listen((value) {
          _update((state) => state.copyWith(volume: value));
        }),
      )
      ..add(
        _player.stream.rate.listen((value) {
          _update((state) => state.copyWith(rate: value));
        }),
      )
      ..add(
        _player.stream.width.listen((value) {
          _update((state) => state.copyWith(width: value ?? 0));
        }),
      )
      ..add(
        _player.stream.height.listen((value) {
          _update((state) => state.copyWith(height: value ?? 0));
        }),
      )
      ..add(_player.stream.error.listen(_handlePlayerError));
  }

  Future<void> _forceHls() async {
    final isHls =
        source.isHls ||
        Uri.tryParse(source.url)?.path.toLowerCase().endsWith('.m3u8') == true;
    if (!isHls) return;
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    try {
      // UC 等平台的转码地址不一定带 .m3u8 后缀，必须显式指定 HLS demuxer。
      await platform.setProperty('demuxer-lavf-format', 'hls');
    } catch (error) {
      AppLog.instance.warning(
        '设置 HLS 播放参数失败：${sanitizePlaybackError('$error')}',
      );
    }
  }

  @override
  Future<void> open({bool autoPlay = true}) async {
    if (_disposed) return;
    if (autoPlay) MediaPlaybackRegistry.pauseOthers(this);
    _state = _state.copyWith(
      opening: true,
      ready: false,
      playing: false,
      buffering: false,
      completed: false,
      position: Duration.zero,
      buffer: Duration.zero,
      clearError: true,
    );
    notifyListeners();
    try {
      await _forceHls();
      await _player.open(
        Media(source.url, httpHeaders: normalizeMediaHeaders(source.headers)),
        play: autoPlay,
      );
      if (_disposed) return;
      _update((state) => state.copyWith(opening: false, ready: true));
    } catch (error, stack) {
      if (_disposed) return;
      AppLog.instance.warning('媒体播放打开失败：${sanitizePlaybackError('$error')}');
      // 栈只写日志文件，不进入 UI。
      AppLog.instance.warning(sanitizePlaybackError('$stack'));
      _update(
        (state) => state.copyWith(
          opening: false,
          buffering: false,
          playing: false,
          error: mediaPlaybackErrorMessage('$error'),
        ),
      );
    }
  }

  @override
  Future<void> retry() async {
    if (_disposed) return;
    try {
      await _player.stop();
    } catch (_) {
      // stop 失败不阻断重新 open；真正的错误由 open 记录。
    }
    await open();
  }

  @override
  Future<void> play() async {
    if (_disposed) return;
    MediaPlaybackRegistry.pauseOthers(this);
    if (_state.completed) {
      await _player.seek(Duration.zero);
      _update(
        (state) => state.copyWith(completed: false, position: Duration.zero),
      );
    }
    await _player.play();
  }

  @override
  Future<void> pause() async {
    if (_disposed) return;
    await _player.pause();
  }

  @override
  Future<void> playOrPause() async {
    if (_state.playing) {
      await pause();
    } else {
      await play();
    }
  }

  @override
  Future<void> seek(Duration position) async {
    if (_disposed) return;
    final duration = _state.duration;
    var target = position;
    if (target < Duration.zero) target = Duration.zero;
    if (duration > Duration.zero && target > duration) target = duration;
    await _player.seek(target);
    _update((state) => state.copyWith(position: target, completed: false));
  }

  @override
  Future<void> seekBy(Duration delta) async {
    await seek(_state.position + delta);
  }

  @override
  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    final value = volume.clamp(0.0, 100.0).toDouble();
    _update((state) => state.copyWith(volume: value));
    await _player.setVolume(value);
  }

  @override
  Future<void> setRate(double rate) async {
    if (_disposed) return;
    final value = rate.clamp(0.25, 4.0).toDouble();
    _update((state) => state.copyWith(rate: value));
    await _player.setRate(value);
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    await _player.stop();
    _update(
      (state) => state.copyWith(
        playing: false,
        buffering: false,
        position: Duration.zero,
        buffer: Duration.zero,
      ),
    );
  }

  @override
  Widget buildVideoSurface(Widget controls) {
    final controller = _videoController;
    if (controller == null) return controls;
    return Video(
      controller: controller,
      controls: (videoState) => MediaFullscreenScope(
        controller: _VideoStateFullscreen(videoState),
        child: controls,
      ),
      fit: BoxFit.contain,
      fill: const Color(0xFF000000),
      wakelock: true,
      pauseUponEnteringBackgroundMode: true,
      resumeUponEnteringForegroundMode: false,
      onEnterFullscreen: defaultEnterNativeFullscreen,
      onExitFullscreen: _exitFullscreen,
    );
  }

  Future<void> _exitFullscreen() async {
    await defaultExitNativeFullscreen();
    if (AppPlatform.isAndroid) {
      // 退出全屏后恢复应用的 edge-to-edge 策略，与 main.dart 保持一致。
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setSystemUIOverlayStyle(systemBarStyleFor(Brightness.dark));
    }
  }

  void _handlePlayerError(String raw) {
    if (_disposed) return;
    AppLog.instance.warning('媒体播放错误：${sanitizePlaybackError(raw)}');
    _update(
      (state) => state.copyWith(
        opening: false,
        buffering: false,
        playing: false,
        error: mediaPlaybackErrorMessage(raw),
      ),
    );
  }

  void _update(MediaPlaybackState Function(MediaPlaybackState) transform) {
    if (_disposed) return;
    _state = transform(_state);
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    MediaPlaybackRegistry.unregister(this);
    unawaited(_disposePlayer());
    super.dispose();
  }

  Future<void> _disposePlayer() async {
    try {
      await _player.stop();
    } catch (_) {
      // 已停止或已销毁时忽略。
    }
    try {
      await _player.dispose();
    } catch (error) {
      AppLog.instance.warning('媒体播放器释放失败：${sanitizePlaybackError('$error')}');
    }
  }
}

class _VideoStateFullscreen implements MediaFullscreenController {
  _VideoStateFullscreen(this._state);

  final VideoState _state;

  @override
  bool get isFullscreen => _state.isFullscreen();

  @override
  Future<void> toggle() => _state.toggleFullscreen();
}
