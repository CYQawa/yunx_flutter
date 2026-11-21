/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/settings/app_settings.dart';

/// 文件名展示：跟随设置切换“跑马灯滚动 / 多行显示”。
class FileNameText extends StatelessWidget {
  const FileNameText(
    this.text, {
    super.key,
    this.style,
    this.multiLineMaxLines = 3,
  });

  final String text;
  final TextStyle? style;
  final int multiLineMaxLines;

  @override
  Widget build(BuildContext context) {
    final multiLine =
        AppSettingsScope.maybeOf(context)?.fileNameMultiLine ?? false;
    if (multiLine) {
      return Text(
        text,
        maxLines: multiLineMaxLines,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return _MarqueeLine(text: text, style: style);
  }
}

class _MarqueeLine extends StatefulWidget {
  const _MarqueeLine({required this.text, this.style});

  final String text;
  final TextStyle? style;

  @override
  State<_MarqueeLine> createState() => _MarqueeLineState();
}

class _MarqueeLineState extends State<_MarqueeLine> {
  final _controller = ScrollController();
  bool _overflowing = false;
  bool _loopStarted = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _startLoop() {
    if (_loopStarted) return;
    _loopStarted = true;
    unawaited(_runLoop());
  }

  Future<void> _runLoop() async {
    while (mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (!mounted) return;
      if (!_controller.hasClients ||
          _controller.position.maxScrollExtent <= 0) {
        continue;
      }
      final max = _controller.position.maxScrollExtent;
      final duration = Duration(
        milliseconds: (max * 22).clamp(2400, 12000).toInt(),
      );
      await _controller.animateTo(
        max,
        duration: duration,
        curve: Curves.linear,
      );
      if (!mounted) return;
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (!mounted || !_controller.hasClients) return;
      _controller.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final textStyle = widget.style ?? DefaultTextStyle.of(context).style;
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: textStyle),
          maxLines: 1,
          textDirection: direction,
        )..layout();
        final overflows = painter.width > constraints.maxWidth;
        if (!overflows) {
          return Text(
            widget.text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: widget.style,
          );
        }
        if (!_overflowing) {
          _overflowing = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _startLoop();
          });
        }
        return ClipRect(
          child: SingleChildScrollView(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: Row(
              children: [
                Text(widget.text, maxLines: 1, style: widget.style),
                const SizedBox(width: 40),
              ],
            ),
          ),
        );
      },
    );
  }
}
