/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../data/upload/upload_models.dart';
import '../format.dart';

class UploadProgressDialog extends StatelessWidget {
  const UploadProgressDialog({
    super.key,
    required this.progress,
    required this.onCancel,
  });

  final UploadProgress progress;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = progress.count > 1
        ? '正在上传 ${progress.index}/${progress.count}'
        : '正在上传';
    final phase = switch (progress.phase) {
      UploadPhase.preparing => '准备中',
      UploadPhase.uploading => '上传中',
      UploadPhase.finishing => '处理中',
    };
    return AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            progress.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: progress.fraction),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(phase, style: theme.textTheme.bodySmall),
              Text(
                '${formatBytes(progress.sent)} / ${formatBytes(progress.size)}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: progress.cancelling ? null : onCancel,
          child: Text(progress.cancelling ? '正在取消…' : '取消'),
        ),
      ],
    );
  }
}
