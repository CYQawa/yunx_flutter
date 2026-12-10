/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_motion.dart';
import 'media_playback_controller.dart';
import 'media_playback_source.dart';

/// 视频播放器的自绘控制层。
///
/// 不使用 media_kit 自带的 Material 控件：那套控件依赖 `flutter/material.dart`，
/// 在应用的 `material_ui` 主题下会丢失主题，而且没有倍速菜单。这里全部用
/// `material_ui` 绘制，并套一层透明 Material 以保证全屏路由里的 Ink 正常。
class PlayerChrome extends StatefulWidget {
  const PlayerChrome({
    super.key,
    required this.controller,
    required this.source,
    this.enableShortcuts = true,
    this.compact = false,
  });

  final MediaPlaybackController controller;
  final MediaPlaybackSource source;

  /// 内联播放器传 false，避免抢占结果页的滚动键盘焦点。
  final bool enableShortcuts;

  /// 内联卡片位于页面中间，不需要再吃系统导航栏的底部安全区。
  final bool compact;

  @override
  State<PlayerChrome> createState() => _PlayerChromeState();
}

class _PlayerChromeState extends State<PlayerChrome> {
  static const Duration _hideDelay = Duration(seconds: 3);

  final FocusNode _focusNode = FocusNode(debugLabel: 'media-player');
  Timer? _hideTimer;
  Timer? _hintTimer;
  bool _controlsVisible = true;
  String? _hint;
  double? _dragRate;
  bool _lastPlaying = false;
  bool _lastBuffering = false;
  String? _lastError;

  @override
  void initState() {
    super.initState();
    _lastPlaying = widget.controller.state.playing;
    _lastBuffering = widget.controller.state.buffering;
    _lastError = widget.controller.state.error;
    widget.controller.addListener(_onControllerChanged);
    _syncControls(initial: true);
  }

  @override
  void didUpdateWidget(covariant PlayerChrome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _lastPlaying = widget.controller.state.playing;
      _lastBuffering = widget.controller.state.buffering;
      _lastError = widget.controller.state.error;
      _syncControls(initial: true);
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _hintTimer?.cancel();
    widget.controller.removeListener(_onControllerChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final state = widget.controller.state;
    final transitioned =
        state.playing != _lastPlaying ||
        state.error != _lastError ||
        state.buffering != _lastBuffering;
    _lastPlaying = state.playing;
    _lastBuffering = state.buffering;
    _lastError = state.error;
    if (transitioned) {
      _syncControls();
    }
    setState(() {});
  }

  void _syncControls({bool initial = false}) {
    final state = widget.controller.state;
    if (state.error != null || !state.playing) {
      _hideTimer?.cancel();
      if (!_controlsVisible) {
        setState(() => _controlsVisible = true);
      }
      return;
    }
    if (state.buffering) {
      _showControls(autoHide: false);
      return;
    }
    if (initial || _controlsVisible) {
      _scheduleHide();
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    final state = widget.controller.state;
    if (!state.playing || state.error != null || !_controlsVisible) return;
    _hideTimer = Timer(_hideDelay, () {
      if (!mounted) return;
      setState(() => _controlsVisible = false);
    });
  }

  void _showControls({bool autoHide = true}) {
    _hideTimer?.cancel();
    if (!_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    if (autoHide) _scheduleHide();
  }

  void _toggleControls() {
    _focusNode.requestFocus();
    if (_controlsVisible) {
      _hideTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _showControls();
    }
  }

  void _showHint(String message) {
    _hintTimer?.cancel();
    setState(() => _hint = message);
    _hintTimer = Timer(const Duration(milliseconds: 850), () {
      if (!mounted) return;
      setState(() => _hint = null);
    });
  }

  void _seekBy(Duration delta) {
    final controller = widget.controller;
    unawaited(controller.seekBy(delta));
    final sign = delta.isNegative ? '-' : '+';
    _showHint('$sign${delta.inSeconds.abs()} 秒');
    _showControls(autoHide: false);
    _scheduleHide();
  }

  void _onDoubleTap() {
    final width = context.size?.width ?? MediaQuery.sizeOf(context).width;
    final position = _doubleTapPosition;
    if (position == null || width <= 0) return;
    final ratio = position.dx / width;
    if (ratio < 0.34) {
      _seekBy(const Duration(seconds: -10));
    } else if (ratio > 0.66) {
      _seekBy(const Duration(seconds: 10));
    } else {
      unawaited(widget.controller.playOrPause());
      _showControls(autoHide: false);
    }
  }

  Offset? _doubleTapPosition;

  void _onLongPressStart(LongPressStartDetails details) {
    final state = widget.controller.state;
    if (!state.playing || _dragRate != null) return;
    _dragRate = state.rate;
    unawaited(widget.controller.setRate(2.0));
    _showHint('2x 快进中');
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    final previous = _dragRate;
    if (previous == null) return;
    _dragRate = null;
    unawaited(widget.controller.setRate(previous));
    _showHint('已恢复 ${_rateText(previous)}');
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final controller = widget.controller;
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      unawaited(controller.playOrPause());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _seekBy(const Duration(seconds: -5));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _seekBy(const Duration(seconds: 5));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      unawaited(controller.setVolume(controller.state.volume + 5));
      _showHint('音量 ${controller.state.volume.round()}%');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      unawaited(controller.setVolume(controller.state.volume - 5));
      _showHint('音量 ${controller.state.volume.round()}%');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyM) {
      final muted = controller.state.volume <= 0.01;
      unawaited(controller.setVolume(muted ? 100 : 0));
      _showHint(muted ? '已取消静音' : '已静音');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF) {
      final fullscreen = MediaFullscreenScope.maybeOf(context);
      if (fullscreen != null) {
        unawaited(fullscreen.toggle());
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.escape) {
      final fullscreen = MediaFullscreenScope.maybeOf(context);
      if (fullscreen?.isFullscreen == true) {
        unawaited(fullscreen!.toggle());
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final fullscreen = MediaFullscreenScope.maybeOf(context);
    final isFullscreen = fullscreen?.isFullscreen ?? false;

    return Material(
      type: MaterialType.transparency,
      child: Focus(
        focusNode: _focusNode,
        autofocus: widget.enableShortcuts,
        onKeyEvent: widget.enableShortcuts ? _onKeyEvent : null,
        child: MouseRegion(
          onEnter: (_) => _showControls(),
          onHover: (_) => _showControls(),
          onExit: (_) => _scheduleHide(),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 手势层必须在控制层下面：否则父级 onTap 会和按钮竞争，
              // 真机上表现为按钮点不动。
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleControls,
                  onDoubleTapDown: (details) {
                    _doubleTapPosition = details.localPosition;
                  },
                  onDoubleTap: _onDoubleTap,
                  onLongPressStart: _onLongPressStart,
                  onLongPressEnd: _onLongPressEnd,
                  child: const SizedBox.expand(),
                ),
              ),
              IgnorePointer(
                ignoring: !_controlsVisible,
                child: AnimatedOpacity(
                  opacity: _controlsVisible ? 1 : 0,
                  duration:
                      MediaQuery.maybeOf(context)?.disableAnimations == true
                      ? Duration.zero
                      : AppMotion.effectsDefault,
                  curve: AppMotion.effectsCurve,
                  child: _buildControls(
                    context,
                    state,
                    fullscreen,
                    isFullscreen,
                  ),
                ),
              ),
              if ((state.opening || state.buffering) && state.error == null)
                const IgnorePointer(
                  child: Center(
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    ),
                  ),
                ),
              if (state.error != null)
                _PlaybackError(
                  message: state.error!,
                  isFullscreen: isFullscreen,
                  onRetry: () => unawaited(widget.controller.retry()),
                  onExitFullscreen: fullscreen == null
                      ? null
                      : () => unawaited(fullscreen.toggle()),
                ),
              if (_hint != null)
                IgnorePointer(
                  child: Center(
                    child: AnimatedOpacity(
                      opacity: 1,
                      duration: AppMotion.effectsFast,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Text(
                            _hint!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControls(
    BuildContext context,
    MediaPlaybackState state,
    MediaFullscreenController? fullscreen,
    bool isFullscreen,
  ) {
    return SafeArea(
      top: isFullscreen,
      bottom: isFullscreen || !widget.compact,
      left: true,
      right: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 640;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0x66000000),
                  const Color(0x00000000),
                  const Color(0x00000000),
                  const Color(0x99000000),
                ],
                stops: const [0, 0.28, 0.55, 1],
              ),
            ),
            child: Column(
              children: [
                if (isFullscreen)
                  _FullscreenTopBar(
                    title: widget.source.title.isEmpty
                        ? '在线播放'
                        : widget.source.title,
                    subtitle: widget.source.subtitle,
                    onBack: fullscreen == null
                        ? null
                        : () => unawaited(fullscreen.toggle()),
                  ),
                const Spacer(),
                _CenterStatus(
                  state: state,
                  onPlay: () => unawaited(widget.controller.playOrPause()),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: Column(
                    children: [
                      _SeekBar(
                        position: state.position,
                        duration: state.duration,
                        buffer: state.buffer,
                        onSeek: (value) {
                          unawaited(widget.controller.seek(value));
                          _showControls();
                        },
                      ),
                      Row(
                        children: [
                          _iconButton(
                            key: const ValueKey('media-play-pause'),
                            tooltip: state.playing ? '暂停' : '播放',
                            icon: state.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            onPressed: () {
                              _focusNode.requestFocus();
                              unawaited(widget.controller.playOrPause());
                              _showControls();
                            },
                          ),
                          const SizedBox(width: 4),
                          Text(
                            formatPlaybackDuration(state.position),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: Text(
                                '/ ${formatPlaybackDuration(state.duration)}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                          _speedButton(state.rate),
                          if (wide)
                            SizedBox(
                              width: 92,
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 2,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 5,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 10,
                                  ),
                                  activeTrackColor: Colors.white,
                                  inactiveTrackColor: Colors.white30,
                                  thumbColor: Colors.white,
                                  overlayColor: Colors.white24,
                                ),
                                child: Slider(
                                  value: (state.volume / 100).clamp(0.0, 1.0),
                                  onChanged: (value) {
                                    unawaited(
                                      widget.controller.setVolume(value * 100),
                                    );
                                  },
                                ),
                              ),
                            ),
                          _iconButton(
                            tooltip: state.volume <= 0.01 ? '取消静音' : '静音',
                            icon: state.volume <= 0.01
                                ? Icons.volume_off_rounded
                                : Icons.volume_up_rounded,
                            onPressed: () {
                              final muted = state.volume <= 0.01;
                              unawaited(
                                widget.controller.setVolume(muted ? 100 : 0),
                              );
                              _showHint(muted ? '已取消静音' : '已静音');
                              _showControls();
                            },
                          ),
                          if (fullscreen != null)
                            _iconButton(
                              key: const ValueKey('media-fullscreen'),
                              tooltip: isFullscreen ? '退出全屏' : '全屏',
                              icon: isFullscreen
                                  ? Icons.fullscreen_exit_rounded
                                  : Icons.fullscreen_rounded,
                              onPressed: () {
                                unawaited(fullscreen.toggle());
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _speedButton(double rate) {
    return PopupMenuButton<double>(
      tooltip: '播放速度',
      initialValue: rate,
      onSelected: (value) {
        unawaited(widget.controller.setRate(value));
        _showHint('${_rateText(value)} 倍速');
        _showControls();
      },
      itemBuilder: (context) => [
        for (final value in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
          PopupMenuItem<double>(
            value: value,
            child: Row(
              children: [
                if ((rate - value).abs() < 0.01)
                  const Icon(Icons.check, size: 16)
                else
                  const SizedBox(width: 16),
                const SizedBox(width: 8),
                Text('${_rateText(value)} 倍速'),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Text(
          _rateText(rate),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _iconButton({
    Key? key,
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: () {
        _focusNode.requestFocus();
        onPressed();
      },
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 40, height: 40),
      padding: EdgeInsets.zero,
      icon: Icon(icon, color: Colors.white, size: 22),
    );
  }
}

class _CenterStatus extends StatelessWidget {
  const _CenterStatus({required this.state, required this.onPlay});

  final MediaPlaybackState state;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    if (state.opening || state.buffering) {
      return const SizedBox.shrink();
    }
    if (state.completed) {
      return _RoundPlayButton(
        icon: Icons.replay_rounded,
        tooltip: '重新播放',
        onPressed: onPlay,
      );
    }
    if (!state.playing) {
      return _RoundPlayButton(
        icon: Icons.play_arrow_rounded,
        tooltip: '播放',
        onPressed: onPlay,
      );
    }
    return const SizedBox.shrink();
  }
}

class _RoundPlayButton extends StatelessWidget {
  const _RoundPlayButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black54,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Icon(icon, color: Colors.white, size: 38),
          ),
        ),
      ),
    );
  }
}

class _FullscreenTopBar extends StatelessWidget {
  const _FullscreenTopBar({
    required this.title,
    required this.subtitle,
    required this.onBack,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              tooltip: '退出全屏',
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaybackError extends StatelessWidget {
  const _PlaybackError({
    required this.message,
    required this.isFullscreen,
    required this.onRetry,
    required this.onExitFullscreen,
  });

  final String message;
  final bool isFullscreen;
  final VoidCallback onRetry;
  final VoidCallback? onExitFullscreen;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: Colors.white70,
                  size: 36,
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh, size: 17),
                      label: const Text('重试'),
                    ),
                    if (isFullscreen && onExitFullscreen != null)
                      TextButton(
                        onPressed: onExitFullscreen,
                        child: const Text(
                          '退出全屏',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SeekBar extends StatefulWidget {
  const _SeekBar({
    required this.position,
    required this.duration,
    required this.buffer,
    required this.onSeek,
  });

  final Duration position;
  final Duration duration;
  final Duration buffer;
  final ValueChanged<Duration> onSeek;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _dragFraction;

  double _fractionOf(Duration value) {
    final total = widget.duration.inMilliseconds;
    if (total <= 0) return 0;
    return (value.inMilliseconds / total).clamp(0.0, 1.0);
  }

  void _seekToFraction(double fraction, {bool commit = true}) {
    final total = widget.duration.inMilliseconds;
    if (total <= 0) return;
    final value = Duration(milliseconds: (total * fraction).round());
    if (commit) {
      widget.onSeek(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _dragFraction ?? _fractionOf(widget.position);
    final buffered = _fractionOf(
      widget.buffer > widget.duration ? widget.duration : widget.buffer,
    );
    return Semantics(
      key: const ValueKey('media-seek-bar'),
      label: '播放进度',
      value:
          '${formatPlaybackDuration(widget.position)} / '
          '${formatPlaybackDuration(widget.duration)}',
      child: SizedBox(
        height: 28,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                final fraction = (details.localPosition.dx / width).clamp(
                  0.0,
                  1.0,
                );
                setState(() => _dragFraction = fraction);
                _seekToFraction(fraction);
                setState(() => _dragFraction = null);
              },
              onHorizontalDragStart: (details) {
                final fraction = (details.localPosition.dx / width).clamp(
                  0.0,
                  1.0,
                );
                setState(() => _dragFraction = fraction);
              },
              onHorizontalDragUpdate: (details) {
                final fraction = (details.localPosition.dx / width).clamp(
                  0.0,
                  1.0,
                );
                setState(() => _dragFraction = fraction);
              },
              onHorizontalDragEnd: (_) {
                final fraction = _dragFraction;
                setState(() => _dragFraction = null);
                if (fraction != null) _seekToFraction(fraction);
              },
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(height: 3, width: width, color: Colors.white24),
                  Positioned(
                    left: 0,
                    top: 12.5,
                    width: width * buffered,
                    height: 3,
                    child: const ColoredBox(color: Colors.white38),
                  ),
                  Positioned(
                    left: 0,
                    top: 12.5,
                    width: width * active,
                    height: 3,
                    child: const ColoredBox(color: Colors.white),
                  ),
                  Positioned(
                    left: (width * active - 5).clamp(0.0, width - 10),
                    top: 9,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

String _rateText(double rate) {
  final rounded = rate == rate.roundToDouble()
      ? rate.toStringAsFixed(0)
      : rate.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  return '${rounded}x';
}
