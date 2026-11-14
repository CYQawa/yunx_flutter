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
import '../../ui/platform_logo.dart';
import '../../ui/section_label.dart';

class DrivePage extends StatelessWidget {
  const DrivePage({super.key});

  /// 列表组之间的发丝缝
  static const double _gap = 3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shapes = AppShapes.of(context);
    final drives = MockData.drives;
    final videos = MockData.videos;

    return CustomScrollView(
      slivers: [
        buildTopBar(
          tab: MainTab.drive,
          actions: [
            IconButton(
              icon: const Icon(Icons.swap_vert),
              tooltip: '排序',
              onPressed: () => showComingSoon(context, '网盘排序'),
            ),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          sliver: SliverList.list(
            children: [
              _QuotaOverview(
                usedBytes: MockData.usedQuota,
                totalBytes: MockData.totalQuota,
              ),
              const SectionLabel('网盘账号'),
              for (var i = 0; i < drives.length; i++) ...[
                _DriveCard(
                  account: drives[i],
                  shape: RoundedRectangleBorder(
                    borderRadius: shapes.listGroup(i, drives.length),
                  ),
                ),
                if (i != drives.length - 1) const SizedBox(height: _gap),
              ],
              const SectionLabel('视频解析'),
              for (var i = 0; i < videos.length; i++) ...[
                _VideoCard(
                  row: videos[i],
                  shape: RoundedRectangleBorder(
                    borderRadius: shapes.listGroup(i, videos.length),
                  ),
                ),
                if (i != videos.length - 1) const SizedBox(height: _gap),
              ],
              const SizedBox(height: 8),
              Text(
                '账号只保存在本机，不会上传服务器',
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

/// 顶部空间总览。
class _QuotaOverview extends StatelessWidget {
  const _QuotaOverview({required this.usedBytes, required this.totalBytes});

  final int usedBytes;
  final int totalBytes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ratio = totalBytes == 0 ? 0.0 : usedBytes / totalBytes;

    return Card(
      elevation: 0,
      color: scheme.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: AppShapes.of(context).large,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '总空间',
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${formatBytes(usedBytes)} / ${formatBytes(totalBytes)}',
              style: theme.textTheme.headlineMedium?.copyWith(
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 6,
                backgroundColor: scheme.onPrimaryContainer.withValues(alpha: 0.15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 网盘账号卡。
class _DriveCard extends StatelessWidget {
  const _DriveCard({required this.account, required this.shape});

  final DriveAccount account;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final logo = platformLogo(account.id);

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: () => showComingSoon(context, account.name),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Opacity(
                opacity: account.loggedIn ? 1 : 0.45,
                child: logo == null
                    ? Icon(Icons.folder_outlined, size: 40, color: scheme.primary)
                    : Image.asset(logo, width: 40, height: 40, fit: BoxFit.contain),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(account.name, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      account.description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (account.loggedIn && account.totalBytes > 0) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: account.usedRatio,
                          minHeight: 4,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (account.loggedIn)
                const SizedBox(width: 8)
              else
                Text(
                  '登录',
                  style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary),
                ),
              IconButton(
                icon: const Icon(Icons.more_vert),
                tooltip: '更多',
                onPressed: () => showComingSoon(context, '${account.name}菜单'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 视频平台行。
class _VideoCard extends StatelessWidget {
  const _VideoCard({required this.row, required this.shape});

  final VideoPlatformRow row;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final logo = platformLogo(row.id);
    final loggedIn = row.accountCount > 0;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: () => showComingSoon(context, row.name),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Opacity(
                opacity: loggedIn ? 1 : 0.45,
                child: logo == null
                    ? Icon(Icons.play_circle_outline, size: 32, color: scheme.primary)
                    : Image.asset(logo, width: 32, height: 32, fit: BoxFit.contain),
              ),
              const SizedBox(width: 16),
              Expanded(child: Text(row.name, style: theme.textTheme.titleSmall)),
              Text(
                loggedIn ? '共 ${row.accountCount} 个账号' : '未登录',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              TextButton(
                onPressed: () => showComingSoon(context, '${row.name}登录'),
                child: Text(loggedIn ? '管理' : '登录'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
