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
import '../../data/announcement/announcement_models.dart';
import '../../data/announcement/announcement_time.dart';
import '../../ui/remote_image.dart';
import '../../ui/transitions/yunx_open_container.dart';
import 'announcement_controller.dart';
import 'announcement_detail_page.dart';

class AnnouncementListPage extends StatefulWidget {
  const AnnouncementListPage({super.key, required this.controller});

  final AnnouncementController controller;

  static Route<void> route(AnnouncementController controller) {
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (context, animation, secondaryAnimation) =>
          AnnouncementListPage(controller: controller),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.985, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  State<AnnouncementListPage> createState() => _AnnouncementListPageState();
}

class _AnnouncementListPageState extends State<AnnouncementListPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    unawaited(widget.controller.ensureLoaded());
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 180) {
      unawaited(widget.controller.loadMore());
    }
  }

  Future<void> _markAllRead() async {
    final count = await widget.controller.markAllRead();
    if (!mounted || count <= 0) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已将 $count 条公告标为已读')));
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Scaffold(
      appBar: AppBar(
        title: const Text('公告'),
        actions: [
          AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              if (controller.items.isEmpty) return const SizedBox.shrink();
              return TextButton(
                onPressed: controller.unreadCount > 0
                    ? () => unawaited(_markAllRead())
                    : null,
                child: const Text('全部标为已读'),
              );
            },
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: () => unawaited(controller.refresh()),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final items = controller.items;
          if (items.isEmpty) {
            return _buildEmptyState(context, controller);
          }
          return RefreshIndicator(
            onRefresh: controller.refresh,
            child: ListView.builder(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              itemCount: items.length + 1,
              itemBuilder: (context, index) {
                if (index == items.length) {
                  return _buildFooter(context, controller);
                }
                final item = items[index];
                final shape = AppShapes.of(context)
                    .listGroup(index, items.length);
                return Padding(
                  padding: EdgeInsets.only(
                    bottom: index == items.length - 1 ? 0 : 2,
                  ),
                  child: YunXOpenContainer<void>(
                    closedColor: Colors.transparent,
                    openColor: Theme.of(context).colorScheme.surface,
                    closedShape: RoundedRectangleBorder(borderRadius: shape),
                    closedBuilder: (context, open) => _AnnouncementRow(
                      item: item,
                      unread: !controller.isRead(item.id),
                      shape: shape,
                      onTap: open,
                    ),
                    openBuilder: (context, action) => AnnouncementDetailPage(
                      controller: controller,
                      summary: item,
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildFooter(BuildContext context, AnnouncementController controller) {
    if (controller.loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (!controller.hasMore) return const SizedBox(height: 12);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: TextButton(
          onPressed: () => unawaited(controller.loadMore()),
          child: const Text('加载更多'),
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    AnnouncementController controller,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final loading = controller.loading || controller.refreshing;
    final error = controller.error;
    return LayoutBuilder(
      builder: (context, constraints) {
        return RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 32),
            children: [
              SizedBox(
                height: constraints.maxHeight,
                child: Center(
                  child: loading
                      ? const SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              error == null
                                  ? Icons.campaign_outlined
                                  : Icons.error_outline,
                              size: 40,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              error == null ? '暂无公告' : '公告加载失败',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              error ?? '有新公告时会在这里显示',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            if (error != null) ...[
                              const SizedBox(height: 16),
                              FilledButton.tonal(
                                onPressed: () =>
                                    unawaited(controller.refresh()),
                                child: const Text('重试'),
                              ),
                            ],
                          ],
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AnnouncementRow extends StatelessWidget {
  const _AnnouncementRow({
    required this.item,
    required this.unread,
    required this.shape,
    required this.onTap,
  });

  final Announcement item;
  final bool unread;
  final BorderRadius shape;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cover = item.coverImage;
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.isPinned || unread)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            if (item.isPinned) const _PinnedChip(),
                            if (item.isPinned && unread)
                              const SizedBox(width: 8),
                            if (unread)
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: scheme.error,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                      ),
                    Text(
                      item.title.isEmpty ? '无标题公告' : item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    if (item.summary.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.summary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    _Metadata(item: item),
                  ],
                ),
              ),
              if (cover != null && cover.isNotEmpty) ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: 72,
                  height: 72,
                  child: RemoteImage(
                    url: cover,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Metadata extends StatelessWidget {
  const _Metadata({required this.item});

  final Announcement item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          item.displayPublisher,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
        Text('·', style: style),
        Text(relativeTime(item.effectiveTime), style: style),
        Icon(
          Icons.visibility_outlined,
          size: 13,
          color: scheme.onSurfaceVariant,
        ),
        Text('${item.viewCount}', style: style),
      ],
    );
  }
}

class _PinnedChip extends StatelessWidget {
  const _PinnedChip();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '置顶',
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.onTertiaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
