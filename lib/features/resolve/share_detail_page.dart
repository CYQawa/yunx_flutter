/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../data/network/quark_api.dart';
import '../../data/network/quark_models.dart';
import '../../ui/format.dart';

/// 夸克分享详情：列文件、进文件夹、取直链。
class ShareDetailPage extends StatefulWidget {
  const ShareDetailPage({
    super.key,
    required this.shareId,
    this.pwd,
    this.api,
  });

  final String shareId;
  final String? pwd;

  /// 测试时注入
  final QuarkApi? api;

  @override
  State<ShareDetailPage> createState() => _ShareDetailPageState();
}

class _ShareDetailPageState extends State<ShareDetailPage> {
  late final QuarkApi _api = widget.api ?? QuarkApi();

  ShareSession? _session;
  List<ShareFile> _files = const [];
  final List<ShareFile> _path = [];

  bool _loading = true;
  String? _error;
  String? _fetchingFid;

  @override
  void initState() {
    super.initState();
    _loadRoot();
  }

  @override
  void dispose() {
    if (widget.api == null) _api.dispose();
    super.dispose();
  }

  Future<void> _loadRoot() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final session = await _api.getShareToken(widget.shareId, widget.pwd);
      final files = await _api.getShareFiles(
        shareId: widget.shareId,
        stoken: session.stoken,
      );
      if (!mounted) return;
      setState(() {
        _session = session;
        _files = files;
        _path.clear();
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

  Future<void> _openFolder(ShareFile folder) async {
    final session = _session;
    if (session == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await _api.getShareFiles(
        shareId: widget.shareId,
        stoken: session.stoken,
        pdirFid: folder.fid,
      );
      if (!mounted) return;
      setState(() {
        _files = files;
        _path.add(folder);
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

  void _goUp() {
    if (_path.isEmpty) return;
    final parent = _path.length >= 2 ? _path[_path.length - 2] : null;
    _path.removeLast();
    if (parent == null) {
      _loadRoot();
    } else {
      _openFolder(parent);
    }
  }

  Future<void> _onFileTap(ShareFile file) async {
    final session = _session;
    if (session == null) return;

    if (file.isDir) {
      await _openFolder(file);
      return;
    }

    setState(() => _fetchingFid = file.fid);
    try {
      final link = await _api.getDownloadLink(
        fid: file.fid,
        fidToken: file.fidToken,
        shareId: widget.shareId,
        stoken: session.stoken,
      );
      if (!mounted) return;
      setState(() => _fetchingFid = null);
      await _showLinkDialog(link);
    } catch (e) {
      if (!mounted) return;
      setState(() => _fetchingFid = null);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _showLinkDialog(DownloadLink link) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          link.fileName.isEmpty ? '下载直链' : link.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              formatBytes(link.size),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: SingleChildScrollView(
                child: SelectableText(
                  link.url,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(this.context);
              await Clipboard.setData(ClipboardData(text: link.url));
              if (!context.mounted) return;
              Navigator.of(context).pop();
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(const SnackBar(content: Text('直链已复制')));
            },
            child: const Text('复制链接'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: _path.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goUp();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _path.isEmpty ? (_session?.title ?? '分享文件') : _path.last.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: _buildBody(theme),
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 48,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _path.isEmpty ? _loadRoot : _goUp,
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    if (_files.isEmpty) {
      return Center(
        child: Text(
          '这个目录是空的',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: _files.length,
      separatorBuilder: (_, _) => const SizedBox(height: 2),
      itemBuilder: (context, i) => _FileRow(
        file: _files[i],
        fetching: _fetchingFid == _files[i].fid,
        onTap: () => _onFileTap(_files[i]),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.file,
    required this.fetching,
    required this.onTap,
  });

  final ShareFile file;
  final bool fetching;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: fetching ? null : onTap,
        leading: Icon(
          file.isDir ? Icons.folder_outlined : Icons.insert_drive_file_outlined,
          color: file.isDir ? scheme.primary : scheme.onSurfaceVariant,
        ),
        title: Text(
          file.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyLarge,
        ),
        subtitle: file.isDir
            ? null
            : Text(
                formatBytes(file.size),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
        trailing: fetching
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                file.isDir ? Icons.chevron_right : Icons.link,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
      ),
    );
  }
}
