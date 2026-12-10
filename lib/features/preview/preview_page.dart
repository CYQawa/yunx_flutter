/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../data/network/http_client.dart';
import '../../data/system/open_url.dart';
import '../../ui/snackbar.dart';
import '../player/media_playback_source.dart';
import '../player/media_player_view.dart';
import 'preview_kind.dart';

/// 在线预览：图片/文本直接渲染，视频/音频用内置播放器播放。
class PreviewPage extends StatefulWidget {
  const PreviewPage({
    super.key,
    required this.fileName,
    required this.url,
    this.headers = const {},
    this.isHls = false,
    this.playerBuilder,
  });

  final String fileName;
  final String url;
  final Map<String, String> headers;

  /// UC 等平台的转码流地址不一定带 `.m3u8` 后缀。
  final bool isHls;

  /// 测试注入假播放器，避免加载 native media_kit。
  final MediaPlayerBuilder? playerBuilder;

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  final Dio _dio = createApiDio();
  PreviewKind? _kind;
  String? _text;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _kind = PreviewRules.kindOf(widget.fileName);
    _load();
  }

  @override
  void dispose() {
    _dio.close(force: true);
    super.dispose();
  }

  Future<void> _load() async {
    if (_kind != PreviewKind.text) {
      setState(() => _loading = false);
      return;
    }
    try {
      final response = await _dio.getUri<String>(
        Uri.parse(widget.url),
        options: Options(
          headers: widget.headers,
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
        ),
      );
      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        throw Exception('HTTP $status');
      }
      final text = response.data ?? '';
      if (!mounted) return;
      setState(() {
        _text = text.length > 2 * 1024 * 1024
            ? '${text.substring(0, 2 * 1024 * 1024)}\n\n…（文件过大，仅显示前 2MB）'
            : text;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    final dark =
        kind == PreviewKind.image ||
        kind == PreviewKind.video ||
        kind == PreviewKind.audio;
    final scaffold = Scaffold(
      backgroundColor: dark ? Colors.black : null,
      appBar: AppBar(
        title: Text(
          widget.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: dark ? Colors.black : null,
        foregroundColor: dark ? Colors.white : null,
        surfaceTintColor: dark ? Colors.transparent : null,
        actions: kind == PreviewKind.video || kind == PreviewKind.audio
            ? [_mediaMenu()]
            : null,
      ),
      body: _buildBody(context, kind),
    );
    if (!dark) return scaffold;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBarStyleFor(Brightness.dark),
      child: scaffold,
    );
  }

  Widget _mediaMenu() {
    return PopupMenuButton<String>(
      tooltip: '更多',
      icon: const Icon(Icons.more_vert),
      onSelected: (value) {
        if (value == 'copy') {
          unawaited(_copyUrl());
        } else if (value == 'external') {
          unawaited(openExternalUrl(widget.url));
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(value: 'copy', child: Text('复制直链')),
        PopupMenuItem(value: 'external', child: Text('用系统播放器打开')),
      ],
    );
  }

  Future<void> _copyUrl() async {
    await Clipboard.setData(ClipboardData(text: widget.url));
    if (!mounted) return;
    showYunxSnackBar(context, '直链已复制');
  }

  Widget _buildBody(BuildContext context, PreviewKind? kind) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _ErrorView(message: _error!);
    }
    return switch (kind) {
      PreviewKind.image => _image(),
      PreviewKind.text => _textView(context),
      PreviewKind.video || PreviewKind.audio => _player(kind!),
      _ => _unsupported(context),
    };
  }

  Widget _player(PreviewKind kind) {
    final source = MediaPlaybackSource(
      url: widget.url,
      kind: kind == PreviewKind.audio
          ? MediaPlaybackKind.audio
          : MediaPlaybackKind.video,
      title: widget.fileName,
      headers: widget.headers,
      isHls: widget.isHls,
    );
    final builder = widget.playerBuilder ?? defaultMediaPlayerBuilder;
    return builder(source, autoPlay: true);
  }

  Widget _image() {
    return InteractiveViewer(
      minScale: 0.5,
      maxScale: 5,
      child: Center(
        child: Image.network(
          widget.url,
          headers: widget.headers,
          fit: BoxFit.contain,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return const Center(child: CircularProgressIndicator());
          },
          errorBuilder: (_, _, _) =>
              const _ErrorView(message: '图片加载失败，可能直链已过期'),
        ),
      ),
    );
  }

  Widget _textView(BuildContext context) {
    final theme = Theme.of(context);
    return Scrollbar(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SelectableText(
          _text ?? '',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontFamily: 'monospace',
            height: 1.55,
          ),
        ),
      ),
    );
  }

  Widget _unsupported(BuildContext context) {
    return Center(
      child: Text(
        '该文件类型暂不支持在线预览',
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
