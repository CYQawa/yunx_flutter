/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/navigation/app_top_bar.dart';
import '../../app/navigation/main_tab.dart';
import '../../app/theme/app_shapes.dart';
import '../../core/platform.dart';
import '../../data/db/app_database.dart';
import '../../data/download/download_models.dart';
import '../../data/download/download_storage.dart';
import '../../ui/download_live_stats.dart';
import '../../ui/format.dart';
import '../../ui/snackbar.dart';
import '../../ui/wavy_progress.dart';
import 'download_controller.dart';
import 'download_folder_card.dart';

class DownloadPage extends StatelessWidget {
  const DownloadPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = DownloadScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => _DownloadView(controller: controller),
    );
  }
}

class _DownloadView extends StatefulWidget {
  const _DownloadView({required this.controller});

  final DownloadController controller;

  @override
  State<_DownloadView> createState() => _DownloadViewState();
}

class _DownloadViewState extends State<_DownloadView> {
  /// 收起的文件夹组。默认展开；用「收起集合」保存，新增分组默认可见。
  final Set<String> _collapsed = {};

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final tasks = controller.tasks;
    final sections = buildDownloadSections(tasks);
    return CustomScrollView(
      slivers: [
        buildTopBar(tab: MainTab.download),
        if (tasks.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: _EmptyState())
        else ...[
          SliverToBoxAdapter(child: _BatchBar(controller: controller)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            sliver: SliverList.builder(
              itemCount: sections.length,
              itemBuilder: (context, index) {
                final section = sections[index];
                final folder = section.folder;
                if (folder == null) {
                  final task = section.tasks.first;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _TaskCard(
                      controller: controller,
                      task: task,
                      stats: controller.stats[task.id],
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DownloadFolderCard(
                    folder: folder,
                    tasks: section.tasks,
                    stats: controller.stats,
                    controller: controller,
                    expanded: !_collapsed.contains(folder),
                    onToggle: () {
                      setState(() {
                        if (!_collapsed.remove(folder)) {
                          _collapsed.add(folder);
                        }
                      });
                    },
                    onRemove: (task) =>
                        _confirmDeleteTask(context, controller, task),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _BatchBar extends StatelessWidget {
  const _BatchBar({required this.controller});

  final DownloadController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasActive = controller.tasks.any(
      (t) =>
          t.status == DownloadStatus.downloading ||
          t.status == DownloadStatus.queued,
    );
    final hasResumable = controller.tasks.any(
      (t) =>
          t.status == DownloadStatus.paused ||
          t.status == DownloadStatus.failed,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: hasActive ? controller.pauseAll : null,
            icon: const Icon(Icons.pause, size: 16),
            label: const Text('全部暂停'),
          ),
          TextButton.icon(
            onPressed: hasResumable ? controller.resumeAll : null,
            icon: const Icon(Icons.play_arrow, size: 16),
            label: const Text('全部开始'),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: () => _confirmDeleteAll(context, controller),
            icon: Icon(Icons.delete_outline, size: 16, color: scheme.error),
            label: Text('删除全部', style: TextStyle(color: scheme.error)),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.download,
                size: 28,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '暂无下载任务',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '解析分享后点击文件即可加入下载队列\n也可点击右下角按钮手动添加',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.controller,
    required this.task,
    required this.stats,
  });

  final DownloadController controller;
  final DownloadTaskRow task;
  final DownloadStats? stats;

  bool get _isRunning =>
      task.status == DownloadStatus.downloading ||
      task.status == DownloadStatus.queued;
  bool get _isDone => task.status == DownloadStatus.completed;
  bool get _isFailed => task.status == DownloadStatus.failed;
  String get _statusTitle => switch (task.status) {
    DownloadStatus.queued => '等待中',
    DownloadStatus.downloading => '下载中',
    DownloadStatus.paused => '已暂停',
    DownloadStatus.completed => '已完成',
    DownloadStatus.failed => '下载失败',
    _ => '未知状态',
  };

  double get _progress {
    final total = stats?.totalBytes ?? task.totalSize;
    final downloaded = stats?.downloadedBytes ?? task.downloadedSize;
    if (total <= 0) return 0;
    return (downloaded / total).clamp(0, 1);
  }

  String get _statusLine {
    final total = stats?.totalBytes ?? task.totalSize;
    final downloaded = stats?.downloadedBytes ?? task.downloadedSize;
    final size = total > 0
        ? '${formatBytes(downloaded)} / ${formatBytes(total)}'
        : formatBytes(downloaded);
    return '$_statusTitle · $size';
  }

  String get _footer {
    if (_isDone) {
      return '${formatBytes(task.downloadedSize)} · ${formatSpeed(task.avgSpeed)}';
    }
    final total = stats?.totalBytes ?? task.totalSize;
    final downloaded = stats?.downloadedBytes ?? task.downloadedSize;
    final percent = total > 0 ? (downloaded * 100 / total).round() : 0;
    return '已下载 ${formatBytes(downloaded)}'
        '${total > 0 ? ' / ${formatBytes(total)}' : ''} · $percent%';
  }

  String? get _liveStats {
    if (!_isRunning) return null;
    final speed = stats?.bytesPerSecond ?? 0;
    if (speed <= 0) return null;
    final remain = (stats?.totalBytes ?? 0) - (stats?.downloadedBytes ?? 0);
    final eta = remain > 0 ? Duration(seconds: (remain / speed).round()) : null;
    final pieces = [
      formatSpeed(speed.round()),
      if (eta != null) '剩余 ${formatRemain(eta.inMilliseconds)}',
      '${stats?.connections ?? 0} 线程',
    ];
    return pieces.join(' · ');
  }

  IconData get _actionIcon => _isRunning
      ? Icons.pause
      : _isDone
      ? Icons.open_in_new
      : Icons.play_arrow;

  String get _actionTooltip => _isRunning
      ? '暂停'
      : _isDone
      ? '打开'
      : '继续';

  Future<void> _installApk(BuildContext context) async {
    ApkInstallResult result;
    try {
      result = await controller.installApk(task.id);
    } catch (error) {
      if (!context.mounted) return;
      showYunxSnackBar(context, '无法打开安装器：$error');
      return;
    }
    if (!context.mounted) return;
    switch (result) {
      case ApkInstallResult.permissionRequired:
        showYunxSnackBar(context, '请先允许安装未知来源应用');
      case ApkInstallResult.notFound:
        showYunxSnackBar(context, '文件不存在');
      case ApkInstallResult.failed:
        showYunxSnackBar(context, '无法打开安装器');
      case ApkInstallResult.opened:
        break;
    }
  }

  void _onAction(BuildContext context) {
    if (_isRunning) {
      unawaited(controller.pause(task.id));
    } else if (_isDone) {
      unawaited(controller.open(task.id));
    } else {
      unawaited(controller.resume(task.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    final live = _liveStats;
    final failed = _isFailed && task.error.isNotEmpty;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * -8),
          child: child,
        ),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: shapes.large),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.insert_drive_file_outlined,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _statusLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: failed
                                  ? scheme.error
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (AppPlatform.isAndroid &&
                        _isDone &&
                        task.fileName.toLowerCase().endsWith('.apk'))
                      IconButton(
                        onPressed: () => _installApk(context),
                        icon: Icon(Icons.system_update, color: scheme.primary),
                        tooltip: '安装',
                      ),
                    IconButton(
                      onPressed: () => _onAction(context),
                      icon: Icon(
                        _actionIcon,
                        color: _isFailed ? scheme.error : scheme.primary,
                      ),
                      tooltip: _actionTooltip,
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: _isDone
                      ? const SizedBox(width: double.infinity)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DownloadLiveStatsLine(
                              text: live,
                              connecting:
                                  task.status == DownloadStatus.queued ||
                                  (task.status == DownloadStatus.downloading &&
                                      (stats?.bytesPerSecond ?? 0) <= 0),
                              retainLast: task.status == DownloadStatus.paused,
                              color: scheme.primary,
                            ),
                            WavyProgress(
                              value: _progress,
                              color: scheme.primary,
                              trackColor: scheme.surfaceContainerHighest,
                              waving: _isRunning,
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),
                ),
                if (failed) ...[
                  Text(
                    task.error,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _footer,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _confirmDelete(context),
                      icon: Icon(
                        Icons.delete_outline,
                        size: 14,
                        color: scheme.error,
                      ),
                      label: Text('删除', style: TextStyle(color: scheme.error)),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) {
    return _confirmDeleteTask(context, controller, task);
  }
}

/// 删除单个任务（根任务与文件夹组内子任务共用）。
Future<void> _confirmDeleteTask(
  BuildContext context,
  DownloadController controller,
  DownloadTaskRow task,
) async {
  final deleteLocal = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => _DeleteDialog(
      title: '删除任务',
      message: '确定删除「${task.fileName}」吗？',
      allowDeleteLocal: task.status == DownloadStatus.completed,
    ),
  );
  if (deleteLocal == null) return;
  await controller.remove(task.id, deleteLocal: deleteLocal);
}

class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({
    required this.title,
    required this.message,
    required this.allowDeleteLocal,
  });

  final String title;
  final String message;
  final bool allowDeleteLocal;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  bool _deleteLocal = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.message),
          if (widget.allowDeleteLocal) ...[
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _deleteLocal,
              onChanged: (v) => setState(() => _deleteLocal = v ?? false),
              title: const Text('同时删除本地文件'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_deleteLocal),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          child: Text(
            widget.allowDeleteLocal ? '删除' : '删除任务',
            style: TextStyle(color: Theme.of(context).colorScheme.onError),
          ),
        ),
      ],
    );
  }
}

Future<void> _confirmDeleteAll(
  BuildContext context,
  DownloadController controller,
) async {
  final deleteLocal = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => const _DeleteDialog(
      title: '删除全部任务',
      message: '确定删除所有下载任务吗？删除后任务记录将被清除，且不可恢复。',
      allowDeleteLocal: true,
    ),
  );
  if (deleteLocal == null) return;
  await controller.removeAll(deleteLocal: deleteLocal);
}

Future<void> showAddDownloadDialog(
  BuildContext context,
  DownloadController controller,
) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => _AddDownloadDialog(controller: controller),
  );
}

class _AddDownloadDialog extends StatefulWidget {
  const _AddDownloadDialog({required this.controller});

  final DownloadController controller;

  @override
  State<_AddDownloadDialog> createState() => _AddDownloadDialogState();
}

class _AddDownloadDialogState extends State<_AddDownloadDialog> {
  final _url = TextEditingController();
  final _name = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final raw = _url.text.trim();
    final uri = Uri.tryParse(raw);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      setState(
        () => _error = raw.startsWith('magnet:')
            ? '磁力链接需要 Gopeed 引擎：内核未导入或未切换时会直接提示，不会被当成普通链接去下载'
            : '请输入有效的 http/https 下载链接',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final name = _name.text.trim();
    try {
      await widget.controller.enqueue(
        DownloadRequest(
          url: raw,
          fileName: name.isEmpty
              ? Uri.decodeComponent(uri.pathSegments.last)
              : name,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$error';
      });
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    showYunxSnackBar(context, '已加入下载队列');
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('添加下载任务'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppPlatform.isDesktop
                  ? '文件将保存到「设置 → 下载目录」指定的位置'
                  : '下载文件将保存到 Download 目录',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _url,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: '文件直链 URL',
                hintText: '文件直链 URL 或磁力链接',
                border: const OutlineInputBorder(),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: '保存文件名',
                hintText: '留空则使用链接文件名',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('开始下载'),
        ),
      ],
    );
  }
}
