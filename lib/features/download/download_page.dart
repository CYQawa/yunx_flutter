/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../app/navigation/app_top_bar.dart';
import '../../app/navigation/main_tab.dart';
import '../../app/theme/app_shapes.dart';
import '../../ui/coming_soon.dart';
import '../../ui/format.dart';
import '../../ui/mock_data.dart';
import '../../ui/wavy_progress.dart';

class DownloadPage extends StatelessWidget {
  const DownloadPage({super.key, this.tasks = MockData.tasks});

  final List<MockTask> tasks;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        buildTopBar(tab: MainTab.download),
        if (tasks.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: _EmptyState(),
          )
        else ...[
          SliverToBoxAdapter(child: _BatchBar(tasks: tasks)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            sliver: SliverList.separated(
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) => _TaskCard(task: tasks[i]),
            ),
          ),
        ],
      ],
    );
  }
}

/// 批量操作栏：全部暂停 / 全部开始 / 删除全部。
class _BatchBar extends StatelessWidget {
  const _BatchBar({required this.tasks});

  final List<MockTask> tasks;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasActive = tasks.any((t) => t.status == TaskStatus.running);
    final hasResumable = tasks.any((t) => t.status == TaskStatus.paused);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: hasActive ? () => showComingSoon(context, '全部暂停') : null,
            icon: const Icon(Icons.pause, size: 16),
            label: const Text('全部暂停'),
          ),
          TextButton.icon(
            onPressed: hasResumable ? () => showComingSoon(context, '全部开始') : null,
            icon: const Icon(Icons.play_arrow, size: 16),
            label: const Text('全部开始'),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: () => showComingSoon(context, '删除全部'),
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
              child: Icon(Icons.download, size: 28, color: scheme.onSurfaceVariant),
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
  const _TaskCard({required this.task});

  final MockTask task;

  bool get _isRunning => task.status == TaskStatus.running;
  bool get _isDone => task.status == TaskStatus.done;

  String get _statusTitle => switch (task.status) {
        TaskStatus.running => '下载中',
        TaskStatus.paused => '已暂停',
        TaskStatus.done => '已完成',
      };

  String get _statusLine =>
      '$_statusTitle · ${formatBytes(task.receivedBytes)} / ${formatBytes(task.totalBytes)}';

  String get _footerText {
    if (_isDone) return formatBytes(task.totalBytes);
    final percent = (task.progress * 100).clamp(0, 100).toStringAsFixed(0);
    return '已下载 ${formatBytes(task.receivedBytes)} / ${formatBytes(task.totalBytes)} · $percent%';
  }

  String? get _liveStats {
    if (!_isRunning || task.speedBytes <= 0) return null;
    final remainMs =
        (task.totalBytes - task.receivedBytes) ~/ task.speedBytes * 1000;
    return '${formatSpeed(task.speedBytes)} · 剩余 ${formatRemain(remainMs)} · ${task.chunkCount} 线程';
  }

  IconData get _actionIcon => switch (task.status) {
        TaskStatus.running => Icons.pause,
        TaskStatus.paused => Icons.play_arrow,
        TaskStatus.done => Icons.open_in_new,
      };

  void _onAction(BuildContext context) {
    final label = switch (task.status) {
      TaskStatus.running => '暂停',
      TaskStatus.paused => '继续',
      TaskStatus.done => '打开文件',
    };
    showComingSoon(context, label);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    final stats = _liveStats;

    return Card(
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
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _onAction(context),
                  icon: Icon(_actionIcon, color: scheme.primary),
                  tooltip: switch (task.status) {
                    TaskStatus.running => '暂停',
                    TaskStatus.paused => '继续',
                    TaskStatus.done => '打开',
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!_isDone) ...[
              if (stats != null) ...[
                Text(
                  stats,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              WavyProgress(
                value: task.progress,
                color: scheme.primary,
                trackColor: scheme.surfaceContainerHighest,
                waving: _isRunning,
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    _footerText,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showComingSoon(context, '删除任务'),
                  icon: Icon(Icons.delete_outline, size: 14, color: scheme.error),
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
    );
  }
}
