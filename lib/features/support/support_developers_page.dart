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
import '../../data/developer/developer_models.dart';
import '../../data/system/gallery_saver.dart';
import '../../ui/transitions/yunx_open_container.dart';
import 'developer_controller.dart';
import 'developer_detail_page.dart';
import 'developer_widgets.dart';

/// 支持开发者列表。整体布局与公告列表一致：分组圆角卡片 + 容器形变过渡。
class SupportDevelopersPage extends StatefulWidget {
  const SupportDevelopersPage({
    super.key,
    this.onClose,
    this.controller,
    this.gallerySaver = const GallerySaver(),
  });

  final VoidCallback? onClose;

  /// 测试可注入；null 时页面自己创建并释放。
  final DeveloperController? controller;
  final GallerySaver gallerySaver;

  @override
  State<SupportDevelopersPage> createState() => _SupportDevelopersPageState();
}

class _SupportDevelopersPageState extends State<SupportDevelopersPage> {
  late final DeveloperController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? DeveloperController();
    unawaited(_controller.ensureLoaded());
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('支持开发者'),
        leading: BackButton(
          onPressed: widget.onClose ?? () => Navigator.maybePop(context),
        ),
      ),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final items = _controller.items;
    if (items.isEmpty) {
      if (_controller.loading || _controller.refreshing) {
        return const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        );
      }
      if (_controller.error != null) {
        return _StatusView(
          icon: Icons.error_outline,
          title: '开发者列表加载失败',
          message: _controller.error!,
          onRetry: () => unawaited(_controller.refresh()),
        );
      }
      return const _StatusView(
        icon: Icons.volunteer_activism_outlined,
        title: '暂无赞赏信息',
        message: '开发者配置赞赏码后会在这里显示',
      );
    }

    final shapes = AppShapes.of(context);
    return RefreshIndicator(
      onRefresh: _controller.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          if (_controller.usingFallback) ...[
            _FallbackNotice(
              refreshing: _controller.refreshing,
              onRetry: () => unawaited(_controller.refresh()),
            ),
            const SizedBox(height: 12),
          ],
          const _IntroCard(),
          const SizedBox(height: 16),
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == items.length - 1 ? 0 : 2),
              child: _buildDeveloperContainer(
                context,
                items[i],
                shapes.listGroup(i, items.length),
              ),
            ),
          const SizedBox(height: 20),
          const DeveloperComplianceNote(),
        ],
      ),
    );
  }

  Widget _buildDeveloperContainer(
    BuildContext context,
    Developer developer,
    BorderRadius shape,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return YunXOpenContainer<void>(
      closedColor: Colors.transparent,
      openColor: scheme.surface,
      closedShape: RoundedRectangleBorder(borderRadius: shape),
      closedBuilder: (context, open) =>
          _DeveloperRow(developer: developer, shape: shape, onTap: open),
      openBuilder: (context, action) => DeveloperDetailPage(
        developer: developer,
        gallerySaver: widget.gallerySaver,
      ),
    );
  }
}

class _FallbackNotice extends StatelessWidget {
  const _FallbackNotice({required this.refreshing, required this.onRetry});

  final bool refreshing;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '网络不可用，当前展示内置开发者列表',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: refreshing ? null : onRetry,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Text(refreshing ? '刷新中…' : '重试'),
          ),
        ],
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: shapes.largeIncreased,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: scheme.primaryContainer,
            child: Icon(
              Icons.favorite_outline,
              color: scheme.onPrimaryContainer,
              size: 22,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '感谢每一位开发者',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '云析的成长离不开大家的付出。点击开发者查看简介与赞赏码。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.55,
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

class _DeveloperRow extends StatelessWidget {
  const _DeveloperRow({
    required this.developer,
    required this.shape,
    required this.onTap,
  });

  final Developer developer;
  final BorderRadius shape;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: shape),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              DeveloperAvatar(
                name: developer.displayName,
                avatarUrl: developer.avatarUrl,
                size: 52,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      developer.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (developer.bio.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        developer.bio,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusView extends StatelessWidget {
  const _StatusView({
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton.tonal(onPressed: onRetry, child: const Text('重试')),
            ],
          ],
        ),
      ),
    );
  }
}
