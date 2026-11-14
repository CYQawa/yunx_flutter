/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import 'theme/app_theme.dart';

class YunXApp extends StatelessWidget {
  const YunXApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppInfo.displayName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(brightness: Brightness.light),
      darkTheme: buildTheme(brightness: Brightness.dark),
      themeMode: ThemeMode.system,
      builder: (context, child) {
        if (!MediaQuery.highContrastOf(context)) return child!;
        // 系统开启高对比度时切到高对比方案
        return Theme(
          data: buildTheme(
            brightness: Theme.of(context).brightness,
            contrast: AppContrast.high,
          ),
          child: child!,
        );
      },
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppInfo.displayName),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _BuildCard(),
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
      ),
    );
  }
}

class _BuildCard extends StatelessWidget {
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
