/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

// flutter_markdown 的 ThemeData 来自 Flutter Material，而应用主题由 material_ui 提供。
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter;
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/announcement/announcement_models.dart';
import '../../data/announcement/announcement_time.dart';
import '../../data/system/open_url.dart';
import '../../ui/remote_image.dart';
import 'announcement_controller.dart';
import 'announcement_transitions.dart';

class AnnouncementDetailPage extends StatefulWidget {
  const AnnouncementDetailPage({
    super.key,
    required this.controller,
    required this.summary,
  });

  final AnnouncementController controller;
  final Announcement summary;

  static Route<void> route(
    AnnouncementController controller,
    Announcement summary,
  ) {
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (context, animation, secondaryAnimation) =>
          AnnouncementDetailPage(controller: controller, summary: summary),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(opacity: curved, child: child);
      },
    );
  }

  @override
  State<AnnouncementDetailPage> createState() => _AnnouncementDetailPageState();
}

class _AnnouncementDetailPageState extends State<AnnouncementDetailPage> {
  Announcement? _detail;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = refresh
          ? await widget.controller.refreshDetail(widget.summary.id)
          : await widget.controller.loadDetail(widget.summary.id);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _openImages(List<_GalleryImage> images, int index) {
    unawaited(
      Navigator.of(context).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierColor: Colors.black,
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 240),
          pageBuilder: (context, animation, secondaryAnimation) =>
              _AnnouncementImageViewer(
                id: widget.summary.id,
                images: images,
                initialIndex: index,
              ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = _detail ?? widget.summary;
    final gallery = _galleryOf(item);
    return Scaffold(
      appBar: AppBar(
        title: const Text('公告详情'),
        actions: [
          if (_detail != null)
            IconButton(
              tooltip: '刷新',
              onPressed: () => unawaited(_load(refresh: true)),
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Hero(
            tag: announcementHeroTag(item.id),
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: _DetailHeader(item: item),
            ),
          ),
          const SizedBox(height: 18),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            )
          else if (_error != null)
            _DetailError(message: _error!, onRetry: () => unawaited(_load()))
          else ...[
            if ((item.content ?? '').trim().isNotEmpty)
              MarkdownBody(
                data: item.content!.trim(),
                selectable: true,
                styleSheet: _markdownStyle(context),
                onTapLink: (text, href, title) {
                  if (href != null && href.isNotEmpty) {
                    unawaited(openExternalUrl(href));
                  }
                },
                sizedImageBuilder: (config) {
                  if (config.uri.toString().isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: RemoteImage(
                        url: config.uri.toString(),
                        fit: BoxFit.fitWidth,
                        width: double.infinity,
                        height: config.height,
                      ),
                    ),
                  );
                },
              )
            else if (gallery.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  '（本条公告没有正文）',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (gallery.isNotEmpty) ...[
              const SizedBox(height: 18),
              _Gallery(
                id: item.id,
                images: gallery,
                onTap: (index) => _openImages(gallery, index),
              ),
            ],
            const SizedBox(height: 22),
            Divider(color: Theme.of(context).colorScheme.outlineVariant),
            const SizedBox(height: 10),
            Text(
              _footerText(item),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  MarkdownStyleSheet _markdownStyle(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // material_ui 的 TextTheme 没有 fontSize，不能交给
    // MarkdownStyleSheet.fromTheme（它会断言 bodyMedium.fontSize 非空）。
    final base = MarkdownStyleSheet();
    return base.copyWith(
      p: flutter.TextStyle(fontSize: 14, height: 1.65, color: scheme.onSurface),
      h1: flutter.TextStyle(
        fontSize: 22,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      h2: flutter.TextStyle(
        fontSize: 19,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      h3: flutter.TextStyle(
        fontSize: 16,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      blockquoteDecoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(left: BorderSide(color: scheme.primary, width: 3)),
      ),
      code: flutter.TextStyle(
        fontSize: 12.5,
        fontFamily: 'monospace',
        color: scheme.onSurface,
        backgroundColor: scheme.surfaceContainerHighest,
      ),
      codeblockDecoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      listBullet: flutter.TextStyle(fontSize: 14, color: scheme.onSurface),
      a: flutter.TextStyle(
        color: scheme.primary,
        decoration: TextDecoration.underline,
      ),
    );
  }

  String _footerText(Announcement item) {
    final updated =
        parseAnnouncementTime(item.updatedAt) ??
        parseAnnouncementTime(item.publishAt) ??
        parseAnnouncementTime(item.createdAt);
    final timestamp = formatAnnouncementDateTime(updated);
    final author = item.displayPublisher;
    if (timestamp.isEmpty) {
      return author.isEmpty ? '最后更新：暂无时间' : '最后更新：暂无时间 · 作者 $author';
    }
    return author.isEmpty ? '最后更新 $timestamp' : '最后更新 $timestamp · 作者 $author';
  }
}

class _DetailHeader extends StatelessWidget {
  const _DetailHeader({required this.item});

  final Announcement item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final effective = item.effectiveTime;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.isPinned)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: scheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '置顶公告',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onTertiaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Text(
            item.title.isEmpty ? '无标题公告' : item.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _PublisherAvatar(item: item),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.displayPublisher,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                formatAnnouncementDateTime(effective),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                '·',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                relativeTime(effective),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Icon(
                Icons.visibility_outlined,
                size: 13,
                color: scheme.onSurfaceVariant,
              ),
              Text(
                '${item.viewCount}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PublisherAvatar extends StatelessWidget {
  const _PublisherAvatar({required this.item});

  final Announcement item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final avatar = item.publisher.avatarUrl;
    final name = item.displayPublisher;
    if (avatar != null && avatar.isNotEmpty) {
      return ClipOval(
        child: SizedBox(width: 32, height: 32, child: RemoteImage(url: avatar)),
      );
    }
    return CircleAvatar(
      radius: 16,
      backgroundColor: scheme.secondaryContainer,
      child: Text(
        name.isEmpty ? '?' : name.substring(0, 1),
        style: TextStyle(
          color: scheme.onSecondaryContainer,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(Icons.error_outline, size: 40, color: scheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text('公告加载失败', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          FilledButton.tonal(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

class _GalleryImage {
  const _GalleryImage({required this.url, required this.isCover});

  final String url;
  final bool isCover;
}

List<_GalleryImage> _galleryOf(Announcement item) {
  final result = <_GalleryImage>[];
  final cover = item.coverImage;
  if (cover != null && cover.isNotEmpty) {
    result.add(_GalleryImage(url: cover, isCover: true));
  }
  for (final image in item.images) {
    if (image.isEmpty) continue;
    if (image == cover) continue;
    if (result.any((entry) => entry.url == image)) continue;
    result.add(_GalleryImage(url: image, isCover: false));
  }
  return result;
}

class _Gallery extends StatelessWidget {
  const _Gallery({required this.id, required this.images, required this.onTap});

  final String id;
  final List<_GalleryImage> images;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (images.length == 1) {
      return GestureDetector(
        onTap: () => onTap(0),
        child: Hero(
          tag: announcementImageTag(id, 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: RemoteImage(
              url: images.first.url,
              fit: BoxFit.fitWidth,
              width: double.infinity,
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('图片', style: theme.textTheme.titleSmall),
            const Spacer(),
            Text(
              '${images.length} 张',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: images.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final image = images[index];
              return GestureDetector(
                onTap: () => onTap(index),
                child: Stack(
                  children: [
                    Hero(
                      tag: announcementImageTag(id, index),
                      child: SizedBox(
                        width: 132,
                        height: 132,
                        child: RemoteImage(
                          url: image.url,
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    if (image.isCover)
                      Positioned(
                        left: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '封面',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AnnouncementImageViewer extends StatefulWidget {
  const _AnnouncementImageViewer({
    required this.id,
    required this.images,
    required this.initialIndex,
  });

  final String id;
  final List<_GalleryImage> images;
  final int initialIndex;

  @override
  State<_AnnouncementImageViewer> createState() =>
      _AnnouncementImageViewerState();
}

class _AnnouncementImageViewerState extends State<_AnnouncementImageViewer> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.images[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.images.length,
            onPageChanged: (value) => setState(() => _index = value),
            itemBuilder: (context, index) {
              final image = widget.images[index];
              return Hero(
                tag: announcementImageTag(widget.id, index),
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 6,
                  child: Center(
                    child: RemoteImage(url: image.url, fit: BoxFit.contain),
                  ),
                ),
              );
            },
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  '${item.isCover ? '封面' : '图片'} · ${_index + 1} / ${widget.images.length}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
