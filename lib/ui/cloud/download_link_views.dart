/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/network/quark_models.dart';
import '../format.dart';
import '../snackbar.dart';

/// 单文件直链弹窗（解析页 / 个人网盘页共用）。
Future<void> showDownloadLinkDialog(
  BuildContext context,
  DownloadLink link, {
  Future<void> Function(DownloadLink link)? onDownload,
}) async {
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return AlertDialog(
        icon: const Icon(Icons.link),
        title: Text(
          link.fileName.isEmpty ? '下载直链' : link.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatBytes(link.size),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: SelectableText(
                    link.url,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
          if (onDownload != null)
            FilledButton.tonalIcon(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                if (!context.mounted) return;
                await onDownload(link);
              },
              icon: const Icon(Icons.download, size: 18),
              label: const Text('下载'),
            ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link.url));
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              if (!context.mounted) return;
              showYunxSnackBar(context, '直链已复制');
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('复制链接'),
          ),
        ],
      );
    },
  );
}
