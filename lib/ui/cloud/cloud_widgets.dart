/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/settings/app_settings.dart';
import '../../data/network/quark_models.dart';
import '../../features/preview/preview_kind.dart';
import '../format.dart';

/// 列表行行首：有缩略图就画小图，否则画文件夹/文件图标（对应原版 FileLeadingIcon）。
class CloudFileLeading extends StatelessWidget {
  const CloudFileLeading({super.key, required this.file, this.size = 40});

  final ShareFile file;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final thumbnail = file.thumbnail;
    final showThumbnails =
        AppSettingsScope.maybeOf(context)?.cloudThumbnails ?? true;
    // 与 Kotlin 版一致：关闭时一个取图请求都不发；只有图片显示缩略图。
    if (!file.isDir &&
        showThumbnails &&
        thumbnail != null &&
        thumbnail.url.startsWith('https://') &&
        PreviewRules.kindOf(file.name) == PreviewKind.image) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: size,
          height: size,
          color: scheme.surfaceContainerHighest,
          child: Image.network(
            thumbnail.url,
            headers: thumbnail.headers,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _Badge(file: file, size: size),
          ),
        ),
      );
    }
    return _Badge(file: file, size: size);
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.file, required this.size});

  final ShareFile file;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: file.isDir
            ? scheme.secondaryContainer
            : scheme.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      child: Icon(
        file.isDir ? Icons.folder_outlined : Icons.insert_drive_file_outlined,
        size: size / 2,
        color: file.isDir
            ? scheme.onSecondaryContainer
            : scheme.onSurfaceVariant,
      ),
    );
  }
}

/// 分享 / 网盘文件行（对齐原版 ShareFileRow：列表组圆角 + M3 ListItem + 更多按钮）。
class CloudFileRow extends StatelessWidget {
  const CloudFileRow({
    super.key,
    required this.file,
    required this.shape,
    required this.onTap,
    this.onMore,
    this.onLongPress,
    this.selected = false,
    this.showCheckbox = false,
    this.badge,
    this.trailingBusy = false,
  });

  final ShareFile file;
  final BorderRadius shape;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final VoidCallback? onLongPress;
  final bool selected;
  final bool showCheckbox;
  final Widget? badge;
  final bool trailingBusy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subtitle = StringBuffer();
    subtitle.write(file.isDir ? '文件夹' : formatBytes(file.size));
    final time = formatModifyTime(file.updatedAt);
    if (time.isNotEmpty) subtitle.write('  ·  $time');

    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
      borderRadius: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 2,
          ),
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showCheckbox) ...[
                Checkbox(
                  value: selected,
                  onChanged: (_) => onTap(),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 2),
              ],
              CloudFileLeading(file: file),
            ],
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              if (badge != null) ...[const SizedBox(width: 6), badge!],
            ],
          ),
          subtitle: Text(
            subtitle.toString(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (trailingBusy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (onMore != null)
                IconButton(
                  onPressed: onMore,
                  tooltip: '更多',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.more_vert,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              Icon(Icons.chevron_right, color: scheme.outline),
            ],
          ),
        ),
      ),
    );
  }
}

/// 可点击面包屑：根标题 > 目录 1 > 目录 2。
class CloudCrumbBar extends StatefulWidget {
  const CloudCrumbBar({
    super.key,
    required this.rootTitle,
    required this.pathNames,
    required this.onNavigate,
  });

  final String rootTitle;
  final List<String> pathNames;
  final ValueChanged<int> onNavigate;

  @override
  State<CloudCrumbBar> createState() => _CloudCrumbBarState();
}

class _CloudCrumbBarState extends State<CloudCrumbBar> {
  final _controller = ScrollController();

  @override
  void didUpdateWidget(covariant CloudCrumbBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_controller.hasClients) return;
      _controller.animateTo(
        _controller.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final crumbs = [
      widget.rootTitle.isEmpty ? '根目录' : widget.rootTitle,
      ...widget.pathNames,
    ];
    return SizedBox(
      height: 30,
      child: ListView.separated(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        itemCount: crumbs.length,
        separatorBuilder: (_, _) =>
            Icon(Icons.chevron_right, size: 16, color: scheme.outline),
        itemBuilder: (context, index) {
          final last = index == crumbs.length - 1;
          if (last) {
            return Row(
              children: [
                Icon(
                  Icons.folder_open_outlined,
                  size: 16,
                  color: scheme.primary,
                ),
                const SizedBox(width: 4),
                Center(
                  child: Text(
                    crumbs[index],
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            );
          }
          return InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => widget.onNavigate(index),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  crumbs[index],
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 「返回上一级」卡片。
class CloudBackItem extends StatelessWidget {
  const CloudBackItem({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shapes = AppShapes.of(context);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: shapes.large),
      child: InkWell(
        borderRadius: shapes.large,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.arrow_upward, size: 20, color: scheme.primary),
              const SizedBox(width: 10),
              Text(
                '返回上一级',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
