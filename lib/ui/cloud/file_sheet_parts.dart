/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../data/network/quark_models.dart';
import 'cloud_widgets.dart';

/// 文件操作弹窗顶部：文件图标、名称、类型（对齐 Kotlin `FileSheetHeader`）。
class CloudFileSheetHeader extends StatelessWidget {
  const CloudFileSheetHeader({super.key, required this.file});

  final ShareFile file;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        CloudFileLeading(file: file, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                file.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                file.isDir ? '文件夹' : '文件',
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

enum CloudSheetActionTone { primary, error }

/// 一行操作入口：38dp 浅色图标容器 + 标题/说明（对齐 Kotlin `ActionItem`）。
class CloudSheetActionItem extends StatelessWidget {
  const CloudSheetActionItem({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.tone = CloudSheetActionTone.primary,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final CloudSheetActionTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = tone == CloudSheetActionTone.error
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: tone == CloudSheetActionTone.error ? color : null,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 二级步骤标题：返回箭头 + 标题 + 当前文件名，操作中禁用返回。
class CloudSheetStepHeader extends StatelessWidget {
  const CloudSheetStepHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onBack,
    this.backEnabled = true,
  });

  final String title;
  final String subtitle;
  final VoidCallback onBack;
  final bool backEnabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 24, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: backEnabled ? onBack : null,
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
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

/// 二级步骤的统一留白：标题、16dp、正文、底部 32dp。
class CloudSheetStepBody extends StatelessWidget {
  const CloudSheetStepBody({
    super.key,
    required this.header,
    required this.children,
  });

  final Widget header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: 16),
        ...children,
        const SizedBox(height: 32),
      ],
    );
  }
}

/// 底部操作弹窗的最大高度（保留原有 82% 屏幕高度）。
double cloudSheetMaxHeight(BuildContext context) =>
    MediaQuery.sizeOf(context).height * 0.82;

/// 文件夹选择步骤的固定高度：矮屏跟随弹窗上限，高屏最多 600dp。
double cloudSheetPickerHeight(BuildContext context) {
  final maxHeight = cloudSheetMaxHeight(context);
  return maxHeight > 600 ? 600 : maxHeight;
}

/// 弹窗内联错误条。
class CloudSheetInlineError extends StatelessWidget {
  const CloudSheetInlineError({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: scheme.onErrorContainer),
      ),
    );
  }
}
