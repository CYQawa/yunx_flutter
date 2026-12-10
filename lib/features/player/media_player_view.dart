/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/log/app_log.dart';
import 'media_playback_controller.dart';
import 'media_playback_source.dart';
import 'media_player_bootstrap.dart';
import 'player_chrome.dart';

/// 页面注入播放器用的构造器；Widget 测试可以换成假实现，避免加载 native 库。
typedef MediaPlayerBuilder = Widget Function(
  MediaPlaybackSource source, {
  bool autoPlay,
});

Widget defaultMediaPlayerBuilder(
  MediaPlaybackSource source, {
  bool autoPlay = true,
}) {
  return MediaPlayerView(source: source, autoPlay: autoPlay);
}

/// 可复用的在线播放器视图。
class MediaPlayerView extends StatefulWidget {
  const MediaPlayerView({
    super.key,
    required this.source,
    this.autoPlay = true,
    this.controller,
    this.enableShortcuts = true,
    this.compact = false,
  });

  final MediaPlaybackSource source;
  final bool autoPlay;

  /// 测试或特殊场景注入；传入后由本视图负责释放。
  final MediaPlaybackController? controller;

  /// 内联播放器关闭键盘快捷键，避免抢占页面滚动。
  final bool enableShortcuts;

  /// 内联卡片不需要额外底部安全区。
  final bool compact;

  @override
  State<MediaPlayerView> createState() => _MediaPlayerViewState();
}

class _MediaPlayerViewState extends State<MediaPlayerView>
    with WidgetsBindingObserver {
  MediaPlaybackController? _controller;
  String? _fatalError;
  bool _openScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _createController();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 音频没有 Video 组件帮忙处理后台暂停；视频由 media_kit 的 Video 自行暂停。
    if (!widget.source.isAudio) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      final controller = _controller;
      if (controller != null) unawaited(controller.pause());
    }
  }

  @override
  void didUpdateWidget(covariant MediaPlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sourceChanged =
        oldWidget.source.url != widget.source.url ||
        oldWidget.source.kind != widget.source.kind ||
        oldWidget.source.isHls != widget.source.isHls;
    final controllerChanged = !identical(
      oldWidget.controller,
      widget.controller,
    );
    // 注入的 controller 由调用方负责；只有自建 controller 才能在换源时销毁重建。
    if (controllerChanged || (sourceChanged && widget.controller == null)) {
      _disposeController();
      _createController();
    }
  }

  void _createController() {
    _openScheduled = false;
    _fatalError = null;
    if (!widget.source.hasUrl) {
      _fatalError = '没有可播放的直链';
      return;
    }
    if (widget.controller == null &&
        !MediaPlayerBootstrap.ensureInitialized()) {
      _fatalError = '播放器组件加载失败，请重新安装应用';
      return;
    }
    try {
      final controller =
          widget.controller ?? MediaKitPlaybackController(widget.source);
      _controller = controller;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _openScheduled) return;
        _openScheduled = true;
        unawaited(controller.open(autoPlay: widget.autoPlay));
      });
    } catch (error, stack) {
      AppLog.instance.error('创建媒体播放器失败', error: error, stack: stack);
      _fatalError = '播放器组件加载失败，请重新安装应用';
    }
  }

  void _disposeController() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.dispose();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fatalError = _fatalError;
    if (fatalError != null) {
      return _PlayerFailure(
        message: fatalError,
        onRetry: () {
          setState(() {
            _fatalError = null;
            _createController();
          });
        },
      );
    }
    final controller = _controller;
    if (controller == null) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }
    final chrome = PlayerChrome(
      controller: controller,
      source: widget.source,
      enableShortcuts: widget.enableShortcuts,
      compact: widget.compact,
    );
    if (widget.source.isVideo) {
      return controller.buildVideoSurface(chrome);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        _AudioBackdrop(source: widget.source),
        chrome,
      ],
    );
  }
}

class _AudioBackdrop extends StatelessWidget {
  const _AudioBackdrop({required this.source});

  final MediaPlaybackSource source;

  @override
  Widget build(BuildContext context) {
    final artwork = source.artworkUrl.trim();
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B2430), Color(0xFF090B0E)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (artwork.isNotEmpty)
            Opacity(
              opacity: 0.28,
              child: Image.network(
                artwork,
                fit: BoxFit.cover,
                headers: source.artworkHeaders,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x44000000), Color(0xCC000000)],
              ),
            ),
          ),
          Align(
            alignment: const Alignment(0, -0.22),
            child: Container(
              width: 128,
              height: 128,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: const Icon(
                Icons.audiotrack_rounded,
                color: Colors.white70,
                size: 58,
              ),
            ),
          ),
          Align(
            alignment: const Alignment(0, 0.03),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                source.title.isEmpty ? '音频播放' : source.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerFailure extends StatelessWidget {
  const _PlayerFailure({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.play_disabled_rounded,
                color: Colors.white54,
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, height: 1.5),
              ),
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
