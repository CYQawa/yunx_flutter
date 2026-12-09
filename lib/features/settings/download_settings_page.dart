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
import '../../core/platform.dart';
import '../../data/download/gopeed_engine.dart';
import '../../data/settings/app_settings.dart';
import '../../data/system/permissions_client.dart';
import '../../features/download/download_controller.dart';
import '../../ui/snackbar.dart';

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
    if (!AppPlatform.isDesktop) unawaited(_loadPermissions());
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
        title: const Text('其他下载设置'),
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
              ],
            ),
            const SizedBox(height: 20),
            if (!AppPlatform.isDesktop) ...[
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
            ],
            const _SectionLabel('引擎与诊断'),
            _SettingsCard(
              children: [
                _ValueRow(
                  icon: Icons.monitor_heart_outlined,
                  title: '查看引擎状态',
                  subtitle: 'Gopeed 内核端口、并发上限与任务队列',
                  value: '查看',
                  onTap: _showEngineStatus,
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

  Future<void> _showEngineStatus() async {
    final controller = DownloadScope.maybeOf(context);
    GopeedRuntimeStatus status;
    if (controller == null) {
      status = const GopeedRuntimeStatus.stopped();
    } else {
      status = await controller.engineStatus();
    }
    if (!mounted) return;
    final scheme = Theme.of(context).colorScheme;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('引擎状态'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StatusLine('内核', 'Gopeed'),
            _StatusLine(
              '状态',
              status.error != null
                  ? '异常：${status.error}'
                  : status.started
                  ? '运行中'
                  : '未启动',
              color: status.error != null
                  ? scheme.error
                  : status.started
                  ? scheme.primary
                  : null,
            ),
            if (status.started) ...[
              _StatusLine('API 端口', '${status.port ?? '-'}'),
              _StatusLine('并发上限', '${status.maxRunning} 个任务'),
              const Divider(height: 20),
              _StatusLine('任务总数', '${status.total}'),
              _StatusLine(
                '运行 / 等待 / 暂停',
                '${status.running} / ${status.waiting} / ${status.paused}',
              ),
              _StatusLine('完成 / 失败', '${status.completed} / ${status.failed}'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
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
}

class _StatusLine extends StatelessWidget {
  const _StatusLine(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 116,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: color),
          ),
        ),
      ],
    ),
  );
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
