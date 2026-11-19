/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/network/http_client.dart';
import '../../data/system/open_url.dart';
import '../../ui/snackbar.dart';
import 'preview_kind.dart';

/// 在线预览：图片/文本直接渲染；视频/音频提供外部打开（不引入额外播放器依赖）。
class PreviewPage extends StatefulWidget {
  const PreviewPage({
    super.key,
    required this.fileName,
    required this.url,
    this.headers = const {},
  });

  final String fileName;
  final String url;
  final Map<String, String> headers;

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
    return Scaffold(
      backgroundColor:
          kind == PreviewKind.image ? Colors.black : null,
      appBar: AppBar(
        title: Text(widget.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
        backgroundColor:
            kind == PreviewKind.image ? Colors.black54 : null,
        foregroundColor: kind == PreviewKind.image ? Colors.white : null,
      ),
      body: _buildBody(context, kind),
    );
  }

  Widget _buildBody(BuildContext context, PreviewKind? kind) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _ErrorView(message: _error!);
    }
    return switch (kind) {
      PreviewKind.image => _image(),
      PreviewKind.text => _textView(context),
      PreviewKind.video || PreviewKind.audio => _external(context, kind!),
      _ => _unsupported(context),
    };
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
          errorBuilder: (_, _, _) => const _ErrorView(
            message: '图片加载失败，可能直链已过期',
          ),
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

  Widget _external(BuildContext context, PreviewKind kind) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              kind == PreviewKind.video
                  ? Icons.play_circle_outline
                  : Icons.audiotrack_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              kind == PreviewKind.video ? '视频预览' : '音频预览',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              '当前版本不内置媒体播放器，可调用系统浏览器播放该直链。',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () async {
                await openExternalUrl(widget.url);
              },
              icon: const Icon(Icons.open_in_new),
              label: const Text('用系统播放器打开'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: widget.url));
                if (!context.mounted) return;
                showYunxSnackBar(context, '直链已复制');
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('复制直链'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _unsupported(BuildContext context) {
    return Center(
      child: Text(
        '该文件类型暂不支持在线预览',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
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
