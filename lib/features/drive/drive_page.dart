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
import '../../ui/wavy_progress.dart';

class DrivePage extends StatelessWidget {
  const DrivePage({super.key});

  /// 卡片之间的间距，与原版列表一致
  static const double _gap = 12;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final drives = MockData.drives;
    final videos = MockData.videos;

    final items = <Widget>[
      const SectionLabel('网盘账号'),
      Text(
        '登录后即可自动携带凭证解析与下载',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      for (final account in drives) _DriveCard(account: account),
      const SectionLabel('视频解析'),
      for (final row in videos) _VideoCard(row: row),
    ];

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
              for (var i = 0; i < items.length; i++) ...[
                items[i],
                if (i != items.length - 1) const SizedBox(height: _gap),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 网盘账号卡：独立卡片，形状与视频卡一致。
class _DriveCard extends StatelessWidget {
  const _DriveCard({required this.account});

  final DriveAccount account;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final logo = platformLogo(account.id);
    final hasQuota = account.loggedIn && account.totalBytes > 0;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: AppShapes.of(context).large,
      ),
      child: InkWell(
        borderRadius: AppShapes.of(context).large,
        onTap: account.loggedIn
            ? () => showComingSoon(context, account.name)
            : () => showComingSoon(context, '${account.name}登录'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Opacity(
                opacity: account.loggedIn ? 1 : 0.45,
                child: logo == null
                    ? Icon(Icons.folder_outlined, size: 40, color: scheme.primary)
                    : Image.asset(logo, width: 40, height: 40, fit: BoxFit.contain),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        account.description,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (hasQuota) ...[
                        const SizedBox(height: 8),
                        Text(
                          '已用 ${formatBytes(account.usedBytes)} / ${formatBytes(account.totalBytes)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 4,
                          child: WavyProgress(
                            value: account.usedRatio,
                            color: scheme.primary,
                            trackColor: scheme.surfaceContainerHighest,
                            waving: false,
                            height: 4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (account.loggedIn)
                IconButton(
                  icon: Icon(Icons.more_vert, color: scheme.onSurfaceVariant),
                  tooltip: '更多',
                  onPressed: () => showComingSoon(context, '${account.name}账号'),
                )
              else
                Text(
                  '去登录',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 视频平台卡：版式与网盘卡对齐。
class _VideoCard extends StatelessWidget {
  const _VideoCard({required this.row});

  final VideoPlatformRow row;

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
      shape: RoundedRectangleBorder(
        borderRadius: AppShapes.of(context).large,
      ),
      child: InkWell(
        borderRadius: AppShapes.of(context).large,
        onTap: () => showComingSoon(context, row.name),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Opacity(
                opacity: loggedIn ? 1 : 0.45,
                child: logo == null
                    ? Icon(Icons.play_circle_outline, size: 40, color: scheme.primary)
                    : Image.asset(logo, width: 40, height: 40, fit: BoxFit.contain),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        loggedIn ? '共 ${row.accountCount} 个账号' : '未登录',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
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
