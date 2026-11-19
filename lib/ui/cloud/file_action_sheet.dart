/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/auth/account_repository.dart';
import '../../data/cloud/drive_provider.dart';
import '../../data/network/quark_models.dart';
import 'cloud_widgets.dart';

/// 网盘页文件操作底部弹窗：主菜单与移动/分享/重命名/删除二级页在同一个
/// `ModalBottomSheet` 内切换，过渡与原版 Kotlin `FileActionSheet` 对齐。
///
/// 分享成功后把 [ShareInfo] 作为弹窗结果返回，由页面展示分享结果对话框。
Future<ShareInfo?> showCloudFileActionSheet(
  BuildContext context, {
  required ShareFile file,
  required DriveProvider provider,
  required Account account,
  required VoidCallback onDownload,
  VoidCallback? onPreview,
  required Future<void> Function(String toDirFid) onMove,
  required Future<void> Function(String newName) onRename,
  required Future<void> Function() onDelete,
  Future<ShareInfo> Function(
    bool withPassword,
    String passcode,
    int expiredType,
  )?
  onShare,
}) {
  return showModalBottomSheet<ShareInfo>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _FileActionSheet(
      file: file,
      provider: provider,
      account: account,
      onDownload: onDownload,
      onPreview: onPreview,
      onMove: onMove,
      onRename: onRename,
      onDelete: onDelete,
      onShare: onShare,
    ),
  );
}

enum _ActionStep { menu, move, share, rename, delete }

class _FileActionSheet extends StatefulWidget {
  const _FileActionSheet({
    required this.file,
    required this.provider,
    required this.account,
    required this.onDownload,
    required this.onPreview,
    required this.onMove,
    required this.onRename,
    required this.onDelete,
    required this.onShare,
  });

  final ShareFile file;
  final DriveProvider provider;
  final Account account;
  final VoidCallback onDownload;
  final VoidCallback? onPreview;
  final Future<void> Function(String toDirFid) onMove;
  final Future<void> Function(String newName) onRename;
  final Future<void> Function() onDelete;
  final Future<ShareInfo> Function(
    bool withPassword,
    String passcode,
    int expiredType,
  )?
  onShare;

  @override
  State<_FileActionSheet> createState() => _FileActionSheetState();
}

class _FileActionSheetState extends State<_FileActionSheet> {
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  _ActionStep _step = _ActionStep.menu;
  bool _busy = false;
  String? _error;

  bool _withPassword = false;
  String _passcode = '';
  late int _expiredType = widget.provider.shareExpireOptions.first.value;
  final _passcodeController = TextEditingController();
  final _nameController = TextEditingController();

  ShareFile get _file => widget.file;

  @override
  void initState() {
    super.initState();
    _nameController.text = _file.name;
  }

  @override
  void dispose() {
    _passcodeController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  String _randomPasscode() {
    final random = Random.secure();
    return String.fromCharCodes([
      for (var i = 0; i < 4; i++)
        _alphabet.codeUnitAt(random.nextInt(_alphabet.length)),
    ]);
  }

  void _go(_ActionStep step) {
    if (_busy) return;
    setState(() {
      _step = step;
      _error = null;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _submitShare() async {
    final onShare = widget.onShare;
    if (onShare == null || _busy) return;
    final mode = widget.provider.sharePasscodeMode;
    final withPassword = switch (mode) {
      SharePasscodeMode.optional => _withPassword,
      SharePasscodeMode.serverGenerated => false,
      _ => true,
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final info = await onShare(
        withPassword,
        withPassword ? _passcode : '',
        _expiredType,
      );
      if (!mounted) return;
      Navigator.of(context).pop(info);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  bool get _canSubmitShare {
    if (_busy || widget.onShare == null) return false;
    return switch (widget.provider.sharePasscodeMode) {
      SharePasscodeMode.optional => !_withPassword || _passcode.length == 4,
      SharePasscodeMode.required => _passcode.length == 4,
      SharePasscodeMode.requiredOrAuto =>
        _passcode.isEmpty || _passcode.length == 4,
      SharePasscodeMode.serverGenerated => true,
    };
  }

  void _setPasscode(String value) {
    final cleaned = value.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    final next = cleaned.length <= 4 ? cleaned : cleaned.substring(0, 4);
    _passcode = next;
    if (_passcodeController.text != next) {
      _passcodeController.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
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
            child: KeyedSubtree(key: ValueKey(_step), child: _buildStep()),
          ),
        ),
      ),
    );
  }

  Widget _buildStep() {
    return switch (_step) {
      _ActionStep.menu => _MenuStep(
        file: _file,
        provider: widget.provider,
        onDownload: () {
          Navigator.of(context).pop();
          widget.onDownload();
        },
        onPreview: widget.onPreview == null
            ? null
            : () {
                Navigator.of(context).pop();
                widget.onPreview!();
              },
        onShare: widget.onShare == null ? null : () => _go(_ActionStep.share),
        onMove: () => _go(_ActionStep.move),
        onRename: () => _go(_ActionStep.rename),
        onDelete: () => _go(_ActionStep.delete),
      ),
      _ActionStep.move => _MoveStep(
        provider: widget.provider,
        account: widget.account,
        busy: _busy,
        error: _error,
        onBack: () => _go(_ActionStep.menu),
        onConfirm: (target) => _run(() => widget.onMove(target)),
      ),
      _ActionStep.share => _ShareStep(
        file: _file,
        provider: widget.provider,
        busy: _busy,
        error: _error,
        withPassword: _withPassword,
        onWithPassword: (value) {
          setState(() {
            _withPassword = value;
            if (value && _passcode.length != 4) {
              _passcode = _randomPasscode();
              _passcodeController.text = _passcode;
            }
          });
        },
        passcodeController: _passcodeController,
        onPasscodeChanged: _setPasscode,
        expiredType: _expiredType,
        onExpiredType: (value) => setState(() => _expiredType = value),
        onBack: () => _go(_ActionStep.menu),
        onSubmit: _canSubmitShare ? _submitShare : null,
      ),
      _ActionStep.rename => _RenameStep(
        file: _file,
        busy: _busy,
        error: _error,
        controller: _nameController,
        onBack: () => _go(_ActionStep.menu),
        onChanged: () => setState(() => _error = null),
        onSubmit: () {
          final name = _nameController.text.trim();
          if (!_renameEnabled(name)) return;
          _run(() => widget.onRename(name));
        },
      ),
      _ActionStep.delete => _DeleteStep(
        file: _file,
        busy: _busy,
        error: _error,
        onBack: () => _go(_ActionStep.menu),
        onConfirm: () => _run(widget.onDelete),
      ),
    };
  }

  bool _renameEnabled(String name) {
    if (_busy) return false;
    if (name == _file.name) return false;
    return _cloudNameError(name) == null;
  }
}

class _MenuStep extends StatelessWidget {
  const _MenuStep({
    required this.file,
    required this.provider,
    required this.onDownload,
    required this.onPreview,
    required this.onShare,
    required this.onMove,
    required this.onRename,
    required this.onDelete,
  });

  final ShareFile file;
  final DriveProvider provider;
  final VoidCallback onDownload;
  final VoidCallback? onPreview;
  final VoidCallback? onShare;
  final VoidCallback onMove;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FileSheetHeader(file: file),
          const SizedBox(height: 16),
          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 8),
          _ActionItem(
            icon: file.isDir
                ? Icons.download_for_offline_outlined
                : Icons.download_outlined,
            title: file.isDir ? '下载文件夹' : '下载',
            subtitle: file.isDir ? '递归下载整个文件夹，保持目录结构' : '使用内置下载功能保存到本机',
            onTap: onDownload,
          ),
          if (onPreview != null)
            _ActionItem(
              icon: Icons.visibility_outlined,
              title: '在线预览',
              subtitle: '不下载，直接在应用内查看',
              onTap: onPreview!,
            ),
          if (onShare != null)
            _ActionItem(
              icon: Icons.share_outlined,
              title: '分享',
              subtitle: '生成分享链接（可设提取码/有效期）',
              onTap: onShare!,
            ),
          _ActionItem(
            icon: Icons.drive_file_move_outlined,
            title: '移动到',
            subtitle: '移动到网盘的其他目录',
            onTap: onMove,
          ),
          _ActionItem(
            icon: Icons.edit_outlined,
            title: '重命名',
            subtitle: '修改文件名',
            onTap: onRename,
          ),
          _ActionItem(
            icon: Icons.delete_outline,
            title: '删除',
            subtitle: '删除网盘文件',
            tone: _ActionTone.error,
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}

class _FileSheetHeader extends StatelessWidget {
  const _FileSheetHeader({required this.file});

  final ShareFile file;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        CloudFileLeading(file: file, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                file.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                file.isDir ? '文件夹' : '文件',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _ActionTone { primary, error }

class _ActionItem extends StatelessWidget {
  const _ActionItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.tone = _ActionTone.primary,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final _ActionTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = tone == _ActionTone.error
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: tone == _ActionTone.error ? color : null,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({
    required this.title,
    required this.subtitle,
    required this.onBack,
    this.backEnabled = true,
  });

  final String title;
  final String subtitle;
  final VoidCallback onBack;
  final bool backEnabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 24, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: backEnabled ? onBack : null,
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepBody extends StatelessWidget {
  const _StepBody({required this.header, required this.children});

  final Widget header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        SizedBox(height: 16),
        ...children,
        const SizedBox(height: 32),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: scheme.onErrorContainer),
      ),
    );
  }
}

class _MoveStep extends StatefulWidget {
  const _MoveStep({
    required this.provider,
    required this.account,
    required this.busy,
    required this.error,
    required this.onBack,
    required this.onConfirm,
  });

  final DriveProvider provider;
  final Account account;
  final bool busy;
  final String? error;
  final VoidCallback onBack;
  final ValueChanged<String> onConfirm;

  @override
  State<_MoveStep> createState() => _MoveStepState();
}

class _MoveStepState extends State<_MoveStep> {
  List<ShareFile> _folders = const [];
  final List<ShareFile> _path = [];
  bool _loading = true;
  String? _error;

  String get _currentFid => _path.isEmpty
      ? widget.provider.rootFid
      : widget.provider.cloudFolderId(_path.last);

  @override
  void initState() {
    super.initState();
    _load(widget.provider.rootFid, const []);
  }

  Future<void> _load(String dirFid, List<ShareFile> path) async {
    setState(() {
      _loading = true;
      _error = null;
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
        _error = e.toString();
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shapes = AppShapes.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepHeader(
          title: '移动到',
          subtitle: widget.provider.platform.displayName,
          onBack: widget.onBack,
          backEnabled: !widget.busy,
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: CloudCrumbBar(
            rootTitle: '我的网盘',
            pathNames: [for (final dir in _path) dir.name],
            onNavigate: _navigate,
          ),
        ),
        SizedBox(
          height: 340,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                )
              : _folders.isEmpty
              ? Center(
                  child: Text(
                    '当前目录没有子文件夹',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  itemCount: _folders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 3),
                  itemBuilder: (context, index) {
                    final folder = _folders[index];
                    return CloudFileRow(
                      file: folder,
                      shape: shapes.listGroup(index, _folders.length),
                      onTap: () => _load(
                        widget.provider.cloudFolderId(folder),
                        [..._path, folder],
                      ),
                    );
                  },
                ),
        ),
        if (widget.error != null) ...[_ErrorBanner(message: widget.error!)],
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          child: FilledButton(
            onPressed: widget.busy || _loading || _error != null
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
                : const Text('移动到此处'),
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class _ShareStep extends StatelessWidget {
  const _ShareStep({
    required this.file,
    required this.provider,
    required this.busy,
    required this.error,
    required this.withPassword,
    required this.onWithPassword,
    required this.passcodeController,
    required this.onPasscodeChanged,
    required this.expiredType,
    required this.onExpiredType,
    required this.onBack,
    required this.onSubmit,
  });

  final ShareFile file;
  final DriveProvider provider;
  final bool busy;
  final String? error;
  final bool withPassword;
  final ValueChanged<bool> onWithPassword;
  final TextEditingController passcodeController;
  final ValueChanged<String> onPasscodeChanged;
  final int expiredType;
  final ValueChanged<int> onExpiredType;
  final VoidCallback onBack;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = provider.sharePasscodeMode;
    return _StepBody(
      header: _StepHeader(
        title: '创建分享',
        subtitle: file.name,
        onBack: onBack,
        backEnabled: !busy,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (mode == SharePasscodeMode.optional) ...[
                Text(
                  '提取码',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('无提取码')),
                    ButtonSegment(value: true, label: Text('设置提取码')),
                  ],
                  selected: {withPassword},
                  showSelectedIcon: false,
                  onSelectionChanged: busy
                      ? null
                      : (selection) => onWithPassword(selection.first),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  child: !withPassword
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: _PasscodeField(
                            controller: passcodeController,
                            onChanged: onPasscodeChanged,
                            enabled: !busy,
                            label: '4 位提取码',
                          ),
                        ),
                ),
              ] else if (mode == SharePasscodeMode.required ||
                  mode == SharePasscodeMode.requiredOrAuto) ...[
                Text(
                  mode == SharePasscodeMode.requiredOrAuto
                      ? '分享必须带提取码，可自定义 4 位（留空由服务端生成）'
                      : '分享必须带 4 位提取码',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                _PasscodeField(
                  controller: passcodeController,
                  onChanged: onPasscodeChanged,
                  enabled: !busy,
                  label: mode == SharePasscodeMode.requiredOrAuto
                      ? '提取码（4 位字母数字，可留空）'
                      : '提取码（4 位字母数字）',
                ),
              ] else ...[
                Text(
                  '提取码',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '提取码由服务端自动生成，分享创建后可在结果里查看',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                '有效期',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in provider.shareExpireOptions)
                    FilterChip(
                      label: Text(option.label),
                      selected: option.value == expiredType,
                      onSelected: busy
                          ? null
                          : (_) => onExpiredType(option.value),
                    ),
                ],
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                _InlineError(message: error!),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy ? null : onSubmit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                child: busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.share_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('创建分享'),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PasscodeField extends StatelessWidget {
  const _PasscodeField({
    required this.controller,
    required this.onChanged,
    required this.enabled,
    required this.label,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String label;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      enabled: enabled,
      maxLength: 4,
      textCapitalization: TextCapitalization.characters,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
      ],
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        border: const OutlineInputBorder(),
      ),
    );
  }
}

class _RenameStep extends StatelessWidget {
  const _RenameStep({
    required this.file,
    required this.busy,
    required this.error,
    required this.controller,
    required this.onBack,
    required this.onChanged,
    required this.onSubmit,
  });

  final ShareFile file;
  final bool busy;
  final String? error;
  final TextEditingController controller;
  final VoidCallback onBack;
  final VoidCallback onChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final name = controller.text.trim();
    final nameError = _cloudNameError(name);
    final enabled = !busy && nameError == null && name != file.name;
    return _StepBody(
      header: _StepHeader(
        title: '重命名',
        subtitle: file.name,
        onBack: onBack,
        backEnabled: !busy,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: controller,
                enabled: !busy,
                onChanged: (_) => onChanged(),
                decoration: InputDecoration(
                  labelText: '新文件名',
                  errorText: nameError,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                _InlineError(message: error!),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: enabled ? onSubmit : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                child: Text(busy ? '重命名中…' : '确认重命名'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DeleteStep extends StatelessWidget {
  const _DeleteStep({
    required this.file,
    required this.busy,
    required this.error,
    required this.onBack,
    required this.onConfirm,
  });

  final ShareFile file;
  final bool busy;
  final String? error;
  final VoidCallback onBack;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _StepBody(
      header: _StepHeader(
        title: '删除文件',
        subtitle: file.name,
        onBack: onBack,
        backEnabled: !busy,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '确定要删除「${file.name}」 吗？',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                _InlineError(message: error!),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy ? null : onConfirm,
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                  minimumSize: const Size.fromHeight(50),
                ),
                child: const Text('删除'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: busy ? null : onBack,
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: const Text('取消'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: scheme.onErrorContainer),
      ),
    );
  }
}

/// 对齐 Kotlin `cloudNameError`。
String? _cloudNameError(String raw) {
  final name = raw.trim();
  if (name.isEmpty) return '名称不能为空';
  if (name == '.' || name == '..') return '名称不能是 . 或 ..';
  if (name.length > 255) return '名称最多 255 个字符';
  if (name.contains('/') ||
      name.contains(r'\') ||
      name.codeUnits.any((code) => code < 0x20)) {
    return '名称不能含 / \\ 或控制字符';
  }
  return null;
}
