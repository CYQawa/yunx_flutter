/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/log/app_log.dart';
import '../../ui/snackbar.dart';

/// 运行日志：Flutter 崩溃 + Android 原生未捕获异常。
class LogPage extends StatefulWidget {
  const LogPage({super.key, this.onClose});

  final VoidCallback? onClose;

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  String _text = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    AppLog.instance.revision.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    AppLog.instance.revision.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final text = await AppLog.instance.readAll();
    if (!mounted) return;
    setState(() {
      _text = text;
      _loading = false;
    });
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _text));
    if (!mounted) return;
    showYunxSnackBar(context, '日志已复制');
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空日志'),
        content: const Text('清空后将无法恢复，确定继续吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await AppLog.instance.clear();
    await _reload();
    if (!mounted) return;
    showYunxSnackBar(context, '日志已清空');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('运行日志'),
        leading: widget.onClose == null
            ? null
            : BackButton(onPressed: widget.onClose),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: '复制',
            onPressed: _loading || _text.isEmpty ? null : _copy,
            icon: const Icon(Icons.copy_outlined),
          ),
          IconButton(
            tooltip: '清空',
            onPressed: _loading ? null : _clear,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _text.trim().isEmpty
          ? const Center(child: Text('暂无日志'))
          : Scrollbar(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                child: SelectableText(
                  _text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    height: 1.45,
                  ),
                ),
              ),
            ),
    );
  }
}
