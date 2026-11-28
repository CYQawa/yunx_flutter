/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/network/share_platform.dart';
import '../../data/settings/app_settings.dart';
import '../../ui/platform_logo.dart';

/// 设置里的“下载线程”页：通用线程数与各平台覆盖值。
class DownloadThreadsPage extends StatelessWidget {
  const DownloadThreadsPage({super.key, this.onClose});

  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('下载线程'),
        leading: BackButton(
          onPressed: onClose ?? () => Navigator.maybePop(context),
        ),
      ),
      body: AnimatedBuilder(
        animation: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const _SectionLabel('下载线程'),
            _SettingsCard(
              children: [
                _ThreadRow(
                  icon: Icons.tune,
                  title: '通用',
                  subtitle: '未单独设置的平台使用这个线程数',
                  value: settings.downloadThreads,
                  onTap: () => _chooseThreads(context, settings, null),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _SectionLabel('按平台设置'),
            _SettingsCard(
              children: [
                for (final platform in SharePlatform.values)
                  if (platform != SharePlatform.github)
                    _ThreadRow(
                      logo: platformLogo(platform.name),
                      title: platform.displayName,
                      subtitle: platform == SharePlatform.xunlei
                          ? '建议保持 8 线程，过高可能被 CDN 拒绝 Range'
                          : '该平台下载使用的线程数',
                      value: settings.downloadThreadsFor(platform.name),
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
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) {
        final theme = Theme.of(context);
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                child: Text('下载线程', style: theme.textTheme.titleMedium),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final value in AppSettings.downloadThreadOptions)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 24,
                        ),
                        title: Text('$value 线程'),
                        trailing: value == current
                            ? Icon(
                                Icons.check,
                                color: theme.colorScheme.primary,
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop(value),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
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
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: AppShapes.of(context).large),
      child: Column(children: children),
    );
  }
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({
    this.icon,
    this.logo,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onTap,
  });

  final IconData? icon;
  final String? logo;
  final String title;
  final String subtitle;
  final int value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final leading = logo != null
        ? Image.asset(logo!, width: 24, height: 24, fit: BoxFit.contain)
        : Icon(
            icon ?? Icons.download_outlined,
            size: 22,
            color: theme.colorScheme.onSurfaceVariant,
          );
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: SizedBox(width: 24, height: 24, child: Center(child: leading)),
      title: Text(title, style: theme.textTheme.bodyLarge),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$value 线程',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
