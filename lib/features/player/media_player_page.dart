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

import '../../app/theme/app_theme.dart';
import '../../data/system/open_url.dart';
import '../../ui/snackbar.dart';
import 'media_playback_source.dart';
import 'media_player_view.dart';

/// 从视频解析结果页打开的独立播放器页。
class MediaPlayerPage extends StatelessWidget {
  const MediaPlayerPage({super.key, required this.source, this.playerBuilder});

  final MediaPlaybackSource source;
  final MediaPlayerBuilder? playerBuilder;

  static Route<void> route({
    required MediaPlaybackSource source,
    MediaPlayerBuilder? playerBuilder,
  }) {
    return MaterialPageRoute<void>(
      builder: (_) =>
          MediaPlayerPage(source: source, playerBuilder: playerBuilder),
    );
  }

  @override
  Widget build(BuildContext context) {
    final builder = playerBuilder ?? defaultMediaPlayerBuilder;
    final player = builder(source, autoPlay: true);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBarStyleFor(Brightness.dark),
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                source.title.isEmpty ? '在线播放' : source.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (source.subtitle.isNotEmpty)
                Text(
                  source.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                ),
            ],
          ),
          actions: [
            PopupMenuButton<String>(
              tooltip: '更多',
              icon: const Icon(Icons.more_vert),
              onSelected: (value) {
                if (value == 'copy') {
                  unawaited(_copy(context));
                } else if (value == 'external') {
                  unawaited(openExternalUrl(source.url));
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'copy', child: Text('复制直链')),
                PopupMenuItem(value: 'external', child: Text('用系统播放器打开')),
              ],
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: player,
      ),
    );
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: source.url));
    if (!context.mounted) return;
    showYunxSnackBar(context, '直链已复制');
  }
}
