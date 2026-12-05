/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/db/app_database.dart';
import '../../data/download/download_models.dart';
import '../../ui/format.dart';
import '../../ui/wavy_progress.dart';
import 'download_controller.dart';

/// 下载页的一个分组：单个根任务，或同一个顶级目录下的全部任务。
class DownloadTaskSection {
  DownloadTaskSection.file(DownloadTaskRow task)
    : folder = null,
      tasks = [task];

  DownloadTaskSection.folder(this.folder, this.tasks);

  final String? folder;
  final List<DownloadTaskRow> tasks;

  bool get isFolder => folder != null;
}

/// 按 Kotlin 原版下载页的口径分组：
/// 无 `/` 的任务照常单独展示，带相对路径的任务按第一个目录名合并成文件夹组。
List<DownloadTaskSection> buildDownloadSections(List<DownloadTaskRow> tasks) {
  final root = <DownloadTaskRow>[];
  final groups = <String, List<DownloadTaskRow>>{};
  for (final task in tasks) {
    final slash = task.fileName.indexOf('/');
    if (slash <= 0) {
      root.add(task);
      continue;
    }
    final folder = task.fileName.substring(0, slash);
    groups.putIfAbsent(folder, () => []).add(task);
  }
  return [
    for (final task in root) DownloadTaskSection.file(task),
    for (final entry in groups.entries)
      DownloadTaskSection.folder(entry.key, entry.value),
  ];
}

/// 文件夹下载组：收起时显示文件夹名、完成数、总进度；展开后显示子任务紧凑行。
class DownloadFolderCard extends StatelessWidget {
  const DownloadFolderCard({
    super.key,
    required this.folder,
    required this.tasks,
    required this.stats,
    required this.controller,
    required this.expanded,
    required this.onToggle,
    required this.onRemove,
  });

  final String folder;
  final List<DownloadTaskRow> tasks;
  final Map<int, DownloadStats> stats;
  final DownloadController controller;
  final bool expanded;
  final VoidCallback onToggle;
  final void Function(DownloadTaskRow task) onRemove;

  int get _completed =>
      tasks.where((task) => task.status == DownloadStatus.completed).length;

  int get _totalSize {
    var total = 0;
    for (final task in tasks) {
      final statTotal = stats[task.id]?.totalBytes ?? 0;
      total += statTotal > 0 ? statTotal : task.totalSize;
    }
    return total;
  }

  int get _downloaded {
    var downloaded = 0;
    for (final task in tasks) {
      downloaded += stats[task.id]?.downloadedBytes ?? task.downloadedSize;
    }
    final total = _totalSize;
    return total > 0 ? downloaded.clamp(0, total) : downloaded;
  }

  double get _fraction {
    final total = _totalSize;
    return total > 0 ? (_downloaded / total).clamp(0.0, 1.0) : 0.0;
  }

  bool get _done => _completed == tasks.length;

  bool get _running =>
      tasks.any((task) => task.status == DownloadStatus.downloading);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: shapes.large),
      child: Column(
        children: [
          InkWell(
            borderRadius: shapes.large,
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.folder_outlined,
                      size: 24,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          folder,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$_completed/${tasks.length} 个文件 · '
                          '${formatBytes(_downloaded)} / ${formatBytes(_totalSize)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _done
                          ? scheme.secondaryContainer
                          : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Text(
                      _done ? '已完成' : '${(_fraction * 100).toInt()}%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _done
                            ? scheme.onSecondaryContainer
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Column(
                    children: [
                      if (!_done)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: WavyProgress(
                            value: _fraction,
                            color: scheme.primary,
                            trackColor: scheme.surfaceContainerHighest,
                            waving: _running,
                            height: 8,
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            for (final task in tasks)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _FolderTaskRow(
                                  folder: folder,
                                  task: task,
                                  stats: stats[task.id],
                                  controller: controller,
                                  onRemove: () => onRemove(task),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _FolderTaskRow extends StatelessWidget {
  const _FolderTaskRow({
    required this.folder,
    required this.task,
    required this.stats,
    required this.controller,
    required this.onRemove,
  });

  final String folder;
  final DownloadTaskRow task;
  final DownloadStats? stats;
  final DownloadController controller;
  final VoidCallback onRemove;

  bool get _isRunning =>
      task.status == DownloadStatus.downloading ||
      task.status == DownloadStatus.queued;
  bool get _isDone => task.status == DownloadStatus.completed;
  bool get _isFailed => task.status == DownloadStatus.failed;

  String get _displayName {
    final prefix = '$folder/';
    return task.fileName.startsWith(prefix)
        ? task.fileName.substring(prefix.length)
        : task.fileName;
  }

  double get _fraction {
    final statTotal = stats?.totalBytes ?? 0;
    final total = statTotal > 0 ? statTotal : task.totalSize;
    final downloaded = stats?.downloadedBytes ?? task.downloadedSize;
    return total > 0 ? (downloaded / total).clamp(0.0, 1.0) : 0.0;
  }

  String get _statusLine {
    final speed = stats?.bytesPerSecond ?? 0;
    final downloaded = stats?.downloadedBytes ?? task.downloadedSize;
    return switch (task.status) {
      DownloadStatus.queued => '等待中',
      DownloadStatus.downloading =>
        speed > 0 ? '下载中 · ${formatSpeed(speed.round())}' : '下载中',
      DownloadStatus.paused => '已暂停',
      DownloadStatus.completed => '已完成 · ${formatBytes(downloaded)}',
      DownloadStatus.failed =>
        task.error.isEmpty ? '下载失败' : '下载失败：${task.error}',
      _ => '等待中',
    };
  }

  IconData get _actionIcon => _isRunning
      ? Icons.pause
      : _isDone
      ? Icons.open_in_new
      : (_isFailed ? Icons.refresh : Icons.play_arrow);

  String get _actionTooltip => _isRunning
      ? '暂停'
      : _isDone
      ? '打开'
      : (_isFailed ? '重试' : '继续');

  void _onAction() {
    if (_isRunning) {
      controller.pause(task.id);
    } else if (_isDone) {
      controller.open(task.id);
    } else if (_isFailed) {
      controller.retry(task.id);
    } else {
      controller.resume(task.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(14);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: radius,
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.insert_drive_file_outlined,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      _statusLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: _isFailed
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _onAction,
                tooltip: _actionTooltip,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _actionIcon,
                  size: 18,
                  color: _isFailed ? scheme.error : scheme.primary,
                ),
              ),
              IconButton(
                onPressed: onRemove,
                tooltip: '删除',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.delete_outline, size: 18, color: scheme.error),
              ),
            ],
          ),
          if (!_isDone)
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 8),
              child: WavyProgress(
                value: _fraction,
                color: _isFailed ? scheme.error : scheme.primary,
                trackColor: scheme.surfaceContainerHighest,
                waving: task.status == DownloadStatus.downloading,
                height: 6,
              ),
            ),
        ],
      ),
    );
  }
}
