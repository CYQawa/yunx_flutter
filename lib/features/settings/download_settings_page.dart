/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/download/download_storage.dart';
import '../../data/settings/app_settings.dart';
import '../../data/system/permissions_client.dart';
import '../../features/download/download_controller.dart';
import '../../ui/snackbar.dart';
import 'download_threads_page.dart';

/// 下载引擎运行设置：并发任务、通知栏与后台保活。
class DownloadSettingsPage extends StatefulWidget {
  const DownloadSettingsPage({super.key, this.onClose});

  final VoidCallback? onClose;

  @override
  State<DownloadSettingsPage> createState() => _DownloadSettingsPageState();
}

class _DownloadSettingsPageState extends State<DownloadSettingsPage> {
  final _permissions = const PermissionsClient();
  PermissionSnapshot? _permissionSnapshot;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPermissions());
  }

  Future<void> _loadPermissions() async {
    final snapshot = await _permissions.status();
    if (!mounted) return;
    setState(() => _permissionSnapshot = snapshot);
  }

  Future<void> _applyToController() async {
    final controller = DownloadScope.maybeOf(context);
    if (controller == null) return;
    await controller.applyDownloadSettings();
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('下载设置'),
        leading: BackButton(
          onPressed: widget.onClose ?? () => Navigator.maybePop(context),
        ),
      ),
      body: AnimatedBuilder(
        animation: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const _SectionLabel('下载调度'),
            _SettingsCard(
              children: [
                _ValueRow(
                  icon: Icons.layers_outlined,
                  title: '最大同时下载任务数',
                  subtitle: '超出的任务由引擎排队，已完成的任务会自动补位',
                  value: '${settings.maxConcurrentDownloads} 个',
                  onTap: () => _chooseMaxConcurrent(settings),
                ),
                _ValueRow(
                  icon: Icons.grain,
                  title: '下载线程',
                  subtitle: '按平台设置并发分片数',
                  value: '${settings.downloadThreads} 线程',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DownloadThreadsPage(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _SectionLabel('通知与后台'),
            _SettingsCard(
              children: [
                _SwitchRow(
                  icon: Icons.notifications_outlined,
                  title: '通知栏下载进度',
                  subtitle: settings.notificationShowSpeed
                      ? '完整通知：进度条 + 下载速度'
                      : '简洁通知：只显示进度，隐藏速度',
                  value: settings.notificationShowSpeed,
                  onChanged: (value) async {
                    await settings.setNotificationShowSpeed(value);
                    await _applyToController();
                  },
                ),
                _SwitchRow(
                  icon: Icons.battery_saver_outlined,
                  title: '锁屏后保持下载',
                  subtitle: settings.keepDownloadWhenLocked
                      ? '使用前台服务保持下载，锁屏后不冻结'
                      : '已关闭，锁屏后系统可能暂停下载',
                  value: settings.keepDownloadWhenLocked,
                  onChanged: (value) async {
                    await settings.setKeepDownloadWhenLocked(value);
                    if (value && mounted) {
                      final snapshot =
                          _permissionSnapshot ?? await _permissions.status();
                      if (!snapshot.batteryIgnored) {
                        await _permissions.requestBatteryOptimization();
                      }
                    }
                    await _applyToController();
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _SectionLabel('保存位置'),
            _SettingsCard(
              children: [
                _ValueRow(
                  icon: Icons.folder_outlined,
                  title: '下载目录',
                  subtitle: settings.hasCustomDownloadDirectory
                      ? '下载完成后保存到自定义文件夹'
                      : '文件保存到系统 Download 目录',
                  value: settings.downloadDirectoryName,
                  onTap: () => _pickDirectory(settings),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              '修改后对新任务生效，正在下载的任务不会被打断。'
              '当前使用 Gopeed 内核，下载限速与失败重试等内核不支持的选项未显示。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseMaxConcurrent(AppSettings settings) async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 4, 24, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('最大同时下载任务数'),
              ),
            ),
            for (final value in AppSettings.maxConcurrentDownloadOptions)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text('$value 个任务'),
                trailing: value == settings.maxConcurrentDownloads
                    ? Icon(
                        Icons.check,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(value),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (selected == null) return;
    await settings.setMaxConcurrentDownloads(selected);
    await _applyToController();
    if (!mounted) return;
    showYunxSnackBar(context, '已设置为 $selected 个并发任务');
  }

  Future<void> _pickDirectory(AppSettings settings) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 4, 24, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('下载目录'),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: const Text('系统下载目录'),
              subtitle: const Text('保存到系统 Download 文件夹'),
              trailing: !settings.hasCustomDownloadDirectory
                  ? Icon(
                      Icons.check,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.of(context).pop('system'),
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('选择文件夹'),
              subtitle: Text(
                settings.hasCustomDownloadDirectory
                    ? '当前：${settings.downloadDirectoryName}'
                    : '使用系统文件选择器指定保存位置',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).pop('pick'),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (action == null) return;
    if (action == 'system') {
      await settings.clearDownloadDirectory();
      if (mounted) showYunxSnackBar(context, '已恢复系统下载目录');
      return;
    }
    try {
      final directory = await const DownloadStorage().pickDirectory();
      if (directory == null) return;
      await settings.setDownloadDirectory(directory.uri, directory.name);
      if (mounted) {
        showYunxSnackBar(context, '下载目录已更新为 ${directory.name}');
      }
    } catch (error) {
      if (mounted) showYunxSnackBar(context, '选择下载目录失败：$error');
    }
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    margin: EdgeInsets.zero,
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    shape: RoundedRectangleBorder(borderRadius: AppShapes.of(context).large),
    child: Column(children: children),
  );
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(icon, color: scheme.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(icon, color: scheme.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Switch(value: value, onChanged: onChanged),
      onTap: () => onChanged(!value),
    );
  }
}
