/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/auth/account_repository.dart';
import '../../data/cloud/drive_provider.dart';
import '../../data/network/quark_models.dart';
import 'cloud_widgets.dart';
import 'file_sheet_parts.dart';

/// 分享页文件操作弹窗（对齐 Kotlin `ResolveFileActionSheet`）。
///
/// 主菜单只有下载/下载文件夹、在线预览、转存；转存目录选择是同一个
/// `ModalBottomSheet` 内的二级内容，不再另开全屏页。
Future<bool?> showShareFileActionSheet(
  BuildContext context, {
  required ShareFile file,
  required DriveProvider provider,
  required Account? account,
  required VoidCallback onDownload,
  required VoidCallback onDownloadFolder,
  VoidCallback? onPreview,
  Future<void> Function(String toDirFid)? onSave,
  VoidCallback? onLoginRequired,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _ShareFileActionSheet(
      file: file,
      provider: provider,
      account: account,
      onDownload: onDownload,
      onDownloadFolder: onDownloadFolder,
      onPreview: onPreview,
      onSave: onSave,
      onLoginRequired: onLoginRequired,
    ),
  );
}

enum _ShareActionStep { menu, save }

class _ShareFileActionSheet extends StatefulWidget {
  const _ShareFileActionSheet({
    required this.file,
    required this.provider,
    required this.account,
    required this.onDownload,
    required this.onDownloadFolder,
    required this.onPreview,
    required this.onSave,
    required this.onLoginRequired,
  });

  final ShareFile file;
  final DriveProvider provider;
  final Account? account;
  final VoidCallback onDownload;
  final VoidCallback onDownloadFolder;
  final VoidCallback? onPreview;
  final Future<void> Function(String toDirFid)? onSave;
  final VoidCallback? onLoginRequired;

  @override
  State<_ShareFileActionSheet> createState() => _ShareFileActionSheetState();
}

class _ShareFileActionSheetState extends State<_ShareFileActionSheet> {
  _ShareActionStep _step = _ShareActionStep.menu;
  bool _busy = false;
  String? _error;

  bool get _canSave => widget.provider.supportsShareSave;

  Future<void> _act(VoidCallback action) async {
    final navigator = Navigator.of(context);
    navigator.pop();
    // 等底部弹窗完全退场，否则下载弹窗会压在弹窗下面，
    // 用户按返回键后才看到它。
    await Future<void>.delayed(const Duration(milliseconds: 260));
    action();
  }

  void _openSave() {
    if (_busy) return;
    if (widget.account == null || widget.onSave == null) {
      final login = widget.onLoginRequired;
      Navigator.of(context).pop();
      unawaited(
        Future<void>.delayed(const Duration(milliseconds: 260)).then((_) {
          login?.call();
        }),
      );
      return;
    }
    setState(() {
      _step = _ShareActionStep.save;
      _error = null;
    });
  }

  Future<void> _save(String toDirFid) async {
    final onSave = widget.onSave;
    if (onSave == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await onSave(toDirFid);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = cloudSheetMaxHeight(context);
    final pickerHeight = cloudSheetPickerHeight(context);
    final isMenu = _step == _ShareActionStep.menu;
    final Widget step;
    if (isMenu) {
      step = _MenuStep(
        file: widget.file,
        canSave: _canSave,
        onDownload: widget.file.isDir
            ? () => _act(widget.onDownloadFolder)
            : () => _act(widget.onDownload),
        onPreview: widget.onPreview == null
            ? null
            : () => _act(widget.onPreview!),
        onSave: _openSave,
      );
    } else {
      step = _SaveStep(
        file: widget.file,
        provider: widget.provider,
        account: widget.account!,
        busy: _busy,
        error: _error,
        onBack: () {
          if (_busy) return;
          setState(() {
            _step = _ShareActionStep.menu;
            _error = null;
          });
        },
        onConfirm: _save,
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: child),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          child: KeyedSubtree(
            key: ValueKey(_step),
            child: isMenu
                ? SingleChildScrollView(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: step,
                  )
                : SizedBox(height: pickerHeight, child: step),
          ),
        ),
      ),
    );
  }
}

class _MenuStep extends StatelessWidget {
  const _MenuStep({
    required this.file,
    required this.canSave,
    required this.onDownload,
    required this.onPreview,
    required this.onSave,
  });

  final ShareFile file;
  final bool canSave;
  final VoidCallback onDownload;
  final VoidCallback? onPreview;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CloudFileSheetHeader(file: file),
          const SizedBox(height: 16),
          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 8),
          CloudSheetActionItem(
            icon: file.isDir
                ? Icons.download_for_offline_outlined
                : Icons.download_outlined,
            title: file.isDir ? '下载文件夹' : '下载',
            subtitle: file.isDir ? '递归下载整个文件夹，保持目录结构' : '获取下载链接并保存到本机',
            onTap: onDownload,
          ),
          if (onPreview != null)
            CloudSheetActionItem(
              icon: Icons.visibility_outlined,
              title: '在线预览',
              subtitle: '不下载，直接在应用内查看',
              onTap: onPreview!,
            ),
          if (canSave)
            CloudSheetActionItem(
              icon: Icons.save_alt,
              title: '转存',
              subtitle: file.isDir ? '把整个文件夹存到我的网盘' : '把文件存到我的网盘',
              onTap: onSave,
            ),
        ],
      ),
    );
  }
}

class _SaveStep extends StatefulWidget {
  const _SaveStep({
    required this.file,
    required this.provider,
    required this.account,
    required this.busy,
    required this.error,
    required this.onBack,
    required this.onConfirm,
  });

  final ShareFile file;
  final DriveProvider provider;
  final Account account;
  final bool busy;
  final String? error;
  final VoidCallback onBack;
  final ValueChanged<String> onConfirm;

  @override
  State<_SaveStep> createState() => _SaveStepState();
}

class _SaveStepState extends State<_SaveStep> {
  List<ShareFile> _folders = const [];
  final List<ShareFile> _path = [];
  bool _loading = true;
  String? _loadError;

  String get _currentFid => _path.isEmpty
      ? widget.provider.rootFid
      : widget.provider.cloudFolderId(_path.last);

  String get _currentName => _path.isEmpty ? '根目录' : _path.last.name;

  @override
  void initState() {
    super.initState();
    _load(widget.provider.rootFid, const []);
  }

  Future<void> _load(String dirFid, List<ShareFile> path) async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final files = await widget.provider.listCloudFiles(
        account: widget.account,
        dirFid: dirFid,
      );
      if (!mounted) return;
      setState(() {
        _folders = [
          for (final file in files)
            if (file.isDir) file,
        ];
        _path
          ..clear()
          ..addAll(path);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.toString();
      });
    }
  }

  void _navigate(int level) {
    if (level >= _path.length) return;
    final keep = _path.sublist(0, level);
    final fid = level == 0
        ? widget.provider.rootFid
        : widget.provider.cloudFolderId(keep.last);
    _load(fid, keep);
  }

  void _goUp() {
    if (_path.isEmpty) return;
    _navigate(_path.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shapes = AppShapes.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CloudSheetStepHeader(
          title: '转存到${widget.provider.platform.displayName}',
          subtitle: widget.file.name,
          onBack: widget.onBack,
          backEnabled: !widget.busy,
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: CloudCrumbBar(
            rootTitle: '根目录',
            pathNames: [for (final dir in _path) dir.name],
            onNavigate: _navigate,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _loadError!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => _load(_currentFid, _path),
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  children: [
                    if (_path.isNotEmpty) ...[
                      CloudBackItem(onTap: _goUp),
                      const SizedBox(height: 8),
                    ],
                    if (_folders.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: Text('当前目录没有子文件夹')),
                      )
                    else
                      for (var i = 0; i < _folders.length; i++) ...[
                        CloudFileRow(
                          file: _folders[i],
                          shape: shapes.listGroup(i, _folders.length),
                          onTap: () => _load(
                            widget.provider.cloudFolderId(_folders[i]),
                            [..._path, _folders[i]],
                          ),
                        ),
                        if (i != _folders.length - 1) const SizedBox(height: 3),
                      ],
                  ],
                ),
        ),
        if (widget.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: CloudSheetInlineError(message: widget.error!),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          child: FilledButton(
            onPressed: widget.busy || _loading || _loadError != null
                ? null
                : () => widget.onConfirm(_currentFid),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            child: widget.busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.folder_outlined, size: 18),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '转存到此目录（$_currentName）',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
