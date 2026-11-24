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

/// 文件夹 / 批量直链列表（只做取直链，不启动下载器）。
Future<void> showFolderLinksSheet(
  BuildContext context,
  List<DownloadLink> links, {
  Future<void> Function(DownloadLink link)? onDownload,
}) async {
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '已获取 ${links.length} 个直链',
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final text = links
                          .map((link) => '${link.fileName}\n${link.url}')
                          .join('\n\n');
                      await Clipboard.setData(ClipboardData(text: text));
                      if (!sheetContext.mounted) return;
                      Navigator.of(sheetContext).pop();
                      if (!context.mounted) return;
                      showYunxSnackBar(context, '直链已复制');
                    },
                    icon: const Icon(Icons.copy_all, size: 18),
                    label: const Text('复制全部'),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: links.length,
                separatorBuilder: (_, _) => const SizedBox(height: 2),
                itemBuilder: (context, index) {
                  final link = links[index];
                  return Card(
                    elevation: 0,
                    margin: EdgeInsets.zero,
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: ListTile(
                      leading: const Icon(Icons.insert_drive_file_outlined),
                      title: Text(
                        link.fileName.isEmpty ? '未命名文件' : link.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(formatBytes(link.size)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onDownload != null)
                            IconButton(
                              tooltip: '下载',
                              icon: const Icon(Icons.download, size: 18),
                              onPressed: () async {
                                Navigator.of(sheetContext).pop();
                                if (!context.mounted) return;
                                await onDownload(link);
                              },
                            ),
                          IconButton(
                            tooltip: '复制直链',
                            icon: const Icon(Icons.copy, size: 18),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: link.url),
                              );
                              if (!context.mounted) return;
                              showYunxSnackBar(context, '直链已复制');
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
