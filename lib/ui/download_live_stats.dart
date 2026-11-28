/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

/// 稳定的下载速度行：退出时保留最后一次文本，避免暂停/继续时先闪空再出现。
class DownloadLiveStatsLine extends StatefulWidget {
  const DownloadLiveStatsLine({
    super.key,
    required this.text,
    required this.connecting,
    required this.color,
  });

  final String? text;
  final bool connecting;
  final Color color;

  @override
  State<DownloadLiveStatsLine> createState() => _DownloadLiveStatsLineState();
}

class _DownloadLiveStatsLineState extends State<DownloadLiveStatsLine> {
  String? _lastText;

  @override
  void initState() {
    super.initState();
    _lastText = widget.text;
  }

  @override
  void didUpdateWidget(covariant DownloadLiveStatsLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    final text = widget.text;
    if (text != null && text.isNotEmpty) _lastText = text;
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text ?? _lastText;
    final show = widget.text != null || widget.connecting;
    final display = text ?? '正在连接…';
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: show ? 1 : 0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, factor, child) => ClipRect(
        child: Align(
          alignment: AlignmentDirectional.topStart,
          widthFactor: 1,
          heightFactor: factor,
          child: Opacity(opacity: factor, child: child),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          display,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: widget.color),
        ),
      ),
    );
  }
}
