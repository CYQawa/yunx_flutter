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
    final preparing = progress.phase == UploadPhase.preparing;
    final phase = switch (progress.phase) {
      UploadPhase.preparing => '准备中（读取并校验文件）',
      UploadPhase.uploading => '上传中',
      UploadPhase.finishing => '处理中',
    };
    // 准备阶段可能在算 MD5/SHA1 或等服务端秒传判断，没有可用的字节进度；
    // 用不确定进度条明确告诉用户「在动」，避免一直停在 0%。
    final value = preparing && progress.sent <= 0 ? null : progress.fraction;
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
          LinearProgressIndicator(value: value),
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

/// 文件选择/读取阶段的占位弹窗。
///
/// Android 的 file_picker 选完文件后会先把 content:// 文档复制到应用缓存，
/// 大文件可能停顿数秒；这个弹窗在拉起选择器前就显示，用户返回应用时能立刻看到反馈。
class UploadPreparingDialog extends StatelessWidget {
  const UploadPreparingDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('准备上传'),
      content: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '正在读取所选文件…',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '文件较大时首次读取可能需要一点时间',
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
