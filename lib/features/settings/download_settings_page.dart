/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../data/network/share_platform.dart';
import '../../data/settings/app_settings.dart';
import '../../app/theme/app_shapes.dart';

/// 设置里的“下载设置”页：线程可按平台单独调整，下载目录与内核保持只读说明。
class DownloadSettingsPage extends StatelessWidget {
  const DownloadSettingsPage({super.key, this.onClose});

  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('下载设置'),
        leading: BackButton(
          onPressed: onClose ?? () => Navigator.maybePop(context),
        ),
      ),
      body: AnimatedBuilder(
        animation: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const _SectionLabel('下载内核'),
            _SettingsCard(
              children: [
                _InfoRow(
                  icon: Icons.memory_outlined,
                  title: '下载引擎',
                  subtitle: '内置 Gopeed 分片下载内核',
                  value: 'Gopeed',
                ),
                _InfoRow(
                  icon: Icons.folder_outlined,
                  title: '下载目录',
                  subtitle: '文件保存到系统 Download 目录，自动避免重名',
                  value: 'Download',
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _SectionLabel('下载线程'),
            _SettingsCard(
              children: [
                _ThreadRow(
                  title: '通用',
                  subtitle: '未单独设置的平台使用这个线程数',
                  value: settings.downloadThreads,
                  onTap: () => _chooseThreads(context, settings, null),
                ),
                for (final platform in SharePlatform.values)
                  if (platform != SharePlatform.github)
                    _ThreadRow(
                      title: platform.displayName,
                      subtitle: platform == SharePlatform.xunlei
                          ? '迅雷固定为 8 线程'
                          : '该平台下载使用的线程数',
                      value: settings.downloadThreadsFor(platform.name),
                      enabled: platform != SharePlatform.xunlei,
                      onTap: () =>
                          _chooseThreads(context, settings, platform.name),
                    ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              '线程数越高不一定越快：部分网盘会限制单连接速度，8～16 线程通常更稳定。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseThreads(
    BuildContext context,
    AppSettings settings,
    String? platform,
  ) async {
    final current = platform == null
        ? settings.downloadThreads
        : settings.downloadThreadsFor(platform);
    final selected = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('下载线程'),
        children: [
          for (final value in AppSettings.downloadThreadOptions)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(value),
              child: Row(
                children: [
                  Expanded(child: Text('$value 线程')),
                  if (value == current)
                    Icon(
                      Icons.check,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    if (selected == null) return;
    await settings.setDownloadThreads(platform, selected);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已设置为 $selected 线程')));
    }
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: AppShapes.of(context).medium),
      child: Column(children: children),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon, color: theme.colorScheme.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Text(
        value,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onTap,
    this.enabled = true,
  });

  final String title;
  final String subtitle;
  final int value;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      enabled: enabled,
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Text(
        '$value 线程',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: enabled
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
      onTap: enabled ? onTap : null,
    );
  }
}
