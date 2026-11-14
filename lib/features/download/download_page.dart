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
import '../../ui/coming_soon.dart';
import '../../ui/format.dart';
import '../../ui/mock_data.dart';

class DownloadPage extends StatelessWidget {
  const DownloadPage({super.key, this.tasks = MockData.tasks});

  final List<MockTask> tasks;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        buildTopBar(tab: MainTab.download),
        if (tasks.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: _EmptyState())
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            sliver: SliverList.separated(
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) => _TaskCard(task: tasks[i]),
            ),
          ),
      ],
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
            Icon(Icons.download_outlined, size: 56, color: scheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text('暂无下载任务', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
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

  String get _statusText => switch (task.status) {
        TaskStatus.running => '下载中',
        TaskStatus.paused => '已暂停',
        TaskStatus.done => '已完成',
      };

  String get _detailText => switch (task.status) {
        TaskStatus.running =>
          '${formatSpeed(task.speedBytes)} · ${formatBytes(task.receivedBytes)} / ${formatBytes(task.totalBytes)}',
        TaskStatus.paused =>
          '${formatBytes(task.receivedBytes)} / ${formatBytes(task.totalBytes)}',
        TaskStatus.done => formatBytes(task.totalBytes),
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final done = task.status == TaskStatus.done;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    task.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  icon: Icon(done ? Icons.more_vert : Icons.close),
                  tooltip: done ? '更多' : '取消',
                  onPressed: () => showComingSoon(context, '任务操作'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  _statusText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: done ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _detailText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: task.progress,
                  minHeight: 6,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (!done)
              Row(
                children: [
                  Text(
                    formatPercent(task.progress),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (task.status == TaskStatus.running)
                    TextButton.icon(
                      onPressed: () => showComingSoon(context, '暂停'),
                      icon: const Icon(Icons.pause, size: 18),
                      label: const Text('暂停'),
                    )
                  else
                    TextButton.icon(
                      onPressed: () => showComingSoon(context, '继续'),
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: const Text('继续'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
