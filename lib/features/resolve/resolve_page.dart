/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../../data/network/share_link_parser.dart';

/// 解析页。真实的解析流程在 P4 接入，这里先放一个识别框验证链接解析。
class ResolvePage extends StatefulWidget {
  const ResolvePage({super.key});

  @override
  State<ResolvePage> createState() => _ResolvePageState();
}

class _ResolvePageState extends State<ResolvePage> {
  final _controller = TextEditingController();
  ParsedShare? _parsed;
  bool _noMatch = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    final parsed = ShareLinkParser.parse(text);
    setState(() {
      _parsed = parsed;
      _noMatch = parsed == null && text.trim().isNotEmpty;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _RecognizeCard(
          controller: _controller,
          parsed: _parsed,
          noMatch: _noMatch,
          onChanged: _onChanged,
        ),
        const SizedBox(height: 16),
        const _BuildCard(),
        const SizedBox(height: 24),
        Text('迁移进度', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final stage in MigrationStage.values) ...[
          _StageTile(stage: stage),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 16),
        Text(
          '${AppInfo.copyright} · ${AppInfo.license}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// 临时识别框：粘贴分享链接后实时显示识别结果。
class _RecognizeCard extends StatelessWidget {
  const _RecognizeCard({
    required this.controller,
    required this.parsed,
    required this.noMatch,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ParsedShare? parsed;
  final bool noMatch;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final result = parsed;

    return Card(
      elevation: 0,
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              onChanged: onChanged,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '粘贴分享链接',
                hintText: '支持各大网盘分享链接与提取码文案',
                border: OutlineInputBorder(),
              ),
            ),
            if (result != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.check_circle, size: 18, color: scheme.primary),
                  const SizedBox(width: 6),
                  Text(result.platform.displayName, style: theme.textTheme.titleSmall),
                ],
              ),
              const SizedBox(height: 4),
              Text('shareId: ${result.shareId}', style: theme.textTheme.bodySmall),
              if (result.pwd != null)
                Text('提取码: ${result.pwd}', style: theme.textTheme.bodySmall),
            ] else if (noMatch) ...[
              const SizedBox(height: 12),
              Text(
                '未识别到支持的网盘链接',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BuildCard extends StatelessWidget {
  const _BuildCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      elevation: 0,
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.cloud_download_outlined, color: scheme.onPrimaryContainer),
                const SizedBox(width: 8),
                Text(
                  '云析 Flutter 版',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _InfoRow('版本', '${AppInfo.version} (${AppInfo.buildNumber})'),
            _InfoRow('平台', _platformLabel()),
          ],
        ),
      ),
    );
  }

  static String _platformLabel() {
    if (kIsWeb) return 'Web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'Android',
      TargetPlatform.windows => 'Windows',
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.macOS => 'macOS',
      TargetPlatform.linux => 'Linux',
      TargetPlatform.fuchsia => 'Fuchsia',
    };
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onPrimaryContainer.withValues(alpha: 0.7),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StageTile extends StatelessWidget {
  const _StageTile({required this.stage});

  final MigrationStage stage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListTile(
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: stage.done ? scheme.primary : scheme.surfaceContainerHighest,
        child: stage.done
            ? Icon(Icons.check, size: 18, color: scheme.onPrimary)
            : Text(
                stage.id,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
      ),
      title: Text(stage.title, style: theme.textTheme.titleSmall),
      subtitle: Text(
        stage.summary,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      trailing: stage.done
          ? const Chip(
              label: Text('已完成'),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
            )
          : null,
    );
  }
}
