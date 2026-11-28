/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 波浪进度条，对应原版的 M3 Expressive `LinearWavyProgressIndicator`。
///
/// 轨道是平直的，已填充部分是正弦波；[waving] 为 true 时波峰滚动。
/// 暂停 / 失败时传 false —— 否则波浪一直滚，看起来像还在下载。
class WavyProgress extends StatefulWidget {
  const WavyProgress({
    super.key,
    required this.value,
    required this.color,
    required this.trackColor,
    this.waving = true,
    this.height = 10,
  });

  final double value;
  final Color color;
  final Color trackColor;
  final bool waving;
  final double height;

  @override
  State<WavyProgress> createState() => WavyProgressState();
}

class WavyProgressState extends State<WavyProgress>
    with TickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  late final AnimationController _progressController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );
  late double _fromValue = widget.value.clamp(0, 1).toDouble();
  late double _toValue = _fromValue;
  late double _displayValue = _fromValue;

  double get animatedValue => _displayValue;

  bool _animationsDisabled = false;

  @override
  void initState() {
    super.initState();
    _progressController.addListener(_onProgressTick);
    _syncAnimation();
  }

  void _onProgressTick() {
    _displayValue =
        _fromValue +
        (_toValue - _fromValue) *
            Curves.easeOutCubic.transform(_progressController.value);
  }

  void _animateProgressTo(double value) {
    if (_animationsDisabled) {
      _progressController.stop();
      _displayValue = value;
      _fromValue = value;
      _toValue = value;
      return;
    }
    _fromValue = _displayValue;
    _toValue = value;
    _progressController.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 系统开启「减弱动画」时不做循环动画
    _animationsDisabled =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (_animationsDisabled) {
      _progressController.stop();
      _displayValue = widget.value.clamp(0, 1).toDouble();
      _fromValue = _displayValue;
      _toValue = _displayValue;
    }
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant WavyProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.value.clamp(0, 1).toDouble();
    if (next != _toValue) {
      _animateProgressTo(next);
    }
    _syncAnimation();
  }

  void _syncAnimation() {
    final shouldWave =
        widget.waving &&
        !_animationsDisabled &&
        widget.value > 0 &&
        widget.value < 1;
    if (shouldWave && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!shouldWave && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: Listenable.merge([_controller, _progressController]),
        builder: (context, _) => CustomPaint(
          painter: _WavyPainter(
            value: _displayValue,
            color: widget.color,
            trackColor: widget.trackColor,
            amplitude: widget.waving ? 2.5 : 0,
            phase: _controller.value,
          ),
        ),
      ),
    );
  }
}

class _WavyPainter extends CustomPainter {
  _WavyPainter({
    required this.value,
    required this.color,
    required this.trackColor,
    required this.amplitude,
    required this.phase,
  });

  final double value;
  final Color color;
  final Color trackColor;
  final double amplitude;
  final double phase;

  static const double _stroke = 4;
  static const double _wavelength = 40;

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(0, centerY),
      Offset(size.width, centerY),
      trackPaint,
    );

    final filled = size.width * value;
    if (filled <= 0) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    if (amplitude == 0) {
      canvas.drawLine(Offset(0, centerY), Offset(filled, centerY), paint);
      return;
    }

    final path = Path()..moveTo(0, centerY);
    for (var x = 0.0; x <= filled; x += 1) {
      final y =
          centerY +
          amplitude *
              math.sin(2 * math.pi * (x / _wavelength) - phase * 2 * math.pi);
      path.lineTo(x, y);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _WavyPainter old) =>
      old.value != value ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.amplitude != amplitude ||
      old.phase != phase;
}
