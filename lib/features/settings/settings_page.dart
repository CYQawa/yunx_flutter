/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/navigation/app_top_bar.dart';
import '../../app/navigation/main_tab.dart';
import '../../app/theme/app_shapes.dart';
import '../../core/constants.dart';
import '../../data/auth/account_repository.dart';
import '../../data/backup/auth_backup_service.dart';
import '../../data/system/open_url.dart';
import '../../data/network/share_platform.dart';
import '../../data/settings/app_settings.dart';
import '../../ui/coming_soon.dart';
import '../../ui/section_label.dart';
import '../../ui/snackbar.dart';
import '../../ui/transitions/yunx_open_container.dart';
import 'about_page.dart';
import 'auth_backup_dialogs.dart';
import 'theme_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.repository});

  final AccountRepository? repository;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.maybeOf(context);
    final thumbnails = settings?.cloudThumbnails ?? true;
    final groups = <_Group>[
      _Group('下载', [
        _Item(
          icon: Icons.settings_suggest_outlined,
          title: '下载引擎',
          value: '内置',
        ),
        _Item(
          icon: Icons.grain,
          title: '下载线程',
          subtitle: '按平台分别设置并发分片数（迅雷固定 8）',
          value: '${settings?.downloadThreadsFor('') ?? AppSettings.defaultDownloadThreads}',
          onTap: settings == null
              ? null
              : () => _showDownloadThreads(settings),
        ),
        _Item(
          icon: Icons.folder_outlined,
          title: '下载目录',
          value: 'Download',
        ),
        _Item(icon: Icons.tune, title: '下载设置'),
      ]),
      _Group('外观', [
        _Item(
          icon: Icons.palette_outlined,
          title: '主题与外观',
          subtitle: '主题色、动态色彩与深色模式',
          openPage: (context, close) => ThemePage(onClose: close),
        ),
        _Item(icon: Icons.translate, title: '语言', subtitle: '界面语言：简体中文'),
      ]),
      _Group('通用', [
        _Item(
          icon: Icons.image_outlined,
          title: '列表缩略图',
          subtitle: thumbnails
              ? '图片文件在列表里显示小图（需要向网盘取图，会多花一点流量）'
              : '已关闭，列表只显示文件图标（不发取图请求）',
          switchValue: thumbnails,
          onSwitch: settings == null
              ? null
              : (v) => unawaited(settings.setCloudThumbnails(v)),
        ),
        _Item(
          icon: Icons.content_paste_outlined,
          title: '自动识别剪贴板',
          subtitle: (settings?.clipboardSuggestEnabled ?? true)
              ? '复制分享链接后自动提示解析'
              : '已关闭，应用不再读取剪贴板',
          switchValue: settings?.clipboardSuggestEnabled ?? true,
          onSwitch: settings == null
              ? null
              : (v) => unawaited(settings.setClipboardSuggestEnabled(v)),
        ),
        _Item(icon: Icons.system_update_alt, title: '检查更新'),
        _Item(icon: Icons.wifi_outlined, title: '网络与更新'),
        _Item(icon: Icons.article_outlined, title: '导出日志'),
      ]),
      _Group('认证备份', [
        _Item(
          icon: Icons.upload_file_outlined,
          title: '导出认证信息',
          subtitle: '使用至少 8 位口令加密网盘与视频平台的 Cookie/JWT 后导出',
          onTap: _exportAuth,
        ),
        _Item(
          icon: Icons.download_outlined,
          title: '导入认证信息',
          subtitle: '选择加密或明文的认证备份文件，恢复网盘与视频平台登录',
          onTap: _importAuth,
        ),
      ]),
      _Group('链接唤起', [_Item(icon: Icons.link_outlined, title: '链接打开')]),
      _Group('关于', [
        _Item(
          icon: Icons.info_outline,
          title: '关于云析',
          subtitle: '版本信息、支持平台与技术说明',
          openPage: (context, close) => AboutPage(
            onClose: close,
            onPreviewOnboarding: () {
              close();
              unawaited(settings?.setOnboardingShown(false));
            },
          ),
        ),
        _Item(icon: Icons.favorite_border, title: '支持开发者'),
        _Item(icon: Icons.forum_outlined, title: 'QQ 交流群', value: '635207650'),
        _Item(
          icon: Icons.code,
          title: 'GitHub 仓库',
          onTap: () => openExternalUrl('https://github.com/CYQawa/YunX'),
        ),
      ]),
    ];

    return CustomScrollView(
      slivers: [
        buildTopBar(tab: MainTab.settings),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          sliver: SliverList.list(
            children: [
              for (final group in groups) ...[
                SectionLabel(group.title),
                _GroupCard(group: group),
              ],
              const SizedBox(height: 24),
              Center(
                child: Text(
                  '${AppInfo.displayName} · ${AppInfo.license}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  AuthBackupService? get _backup {
    final repository = widget.repository;
    return repository == null ? null : AuthBackupService(repository);
  }

  Future<void> _showDownloadThreads(AppSettings settings) async {
    final platformKey = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('下载线程'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop(''),
            child: _ThreadRow(
              title: '通用 / 手动添加',
              value: settings.downloadThreadsFor(''),
            ),
          ),
          for (final platform in SharePlatform.values)
            if (platform != SharePlatform.github)
              SimpleDialogOption(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(platform.name),
                child: _ThreadRow(
                  title: platform.displayName,
                  value: settings.downloadThreadsFor(platform.name),
                ),
              ),
        ],
      ),
    );
    if (platformKey == null || !mounted) return;
    final platform = platformKey.isEmpty
        ? null
        : SharePlatform.values
              .where((item) => item.name == platformKey)
              .firstOrNull;
    final title = platform?.displayName ?? '通用 / 手动添加';
    final current = settings.downloadThreadsFor(platformKey);
    final options = platformKey == 'xunlei'
        ? const [8]
        : AppSettings.downloadThreadOptions;
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(title),
        children: [
          for (final option in options)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(option),
              child: Row(
                children: [
                  Expanded(child: Text('$option 线程')),
                  if (option == current)
                    Icon(
                      Icons.check,
                      size: 20,
                      color: Theme.of(dialogContext).colorScheme.primary,
                    ),
                ],
              ),
            ),
          if (platformKey == 'xunlei')
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Text('迅雷网盘固定 8 线程，避免服务端拒绝并发 Range 请求。'),
            ),
        ],
      ),
    );
    if (value == null) return;
    await settings.setDownloadThreads(platformKey, value);
    if (!mounted) return;
    showYunxSnackBar(context, '已设置为 $value 线程');
  }

  Future<void> _exportAuth() async {
    final service = _backup;
    if (service == null) {
      showComingSoon(context, '导出认证信息');
      return;
    }
    final result = await showExportAuthDialog(context, service);
    if (!mounted || result == null) return;
    showYunxSnackBar(context, result.error ?? '已加密导出到下载目录');
  }

  Future<void> _importAuth() async {
    final service = _backup;
    if (service == null) {
      showComingSoon(context, '导入认证信息');
      return;
    }
    try {
      final file = await service.pickFile();
      if (!mounted || file == null) return;
      String? password;
      if (AuthBackupService.isEncrypted(file.content)) {
        password = await showImportPasswordDialog(context);
        if (!mounted || password == null) return;
      }
      final count = await service.restore(
        content: file.content,
        password: password,
      );
      if (!mounted) return;
      showYunxSnackBar(context, '已恢复 $count 个平台的认证信息');
    } on AuthBackupException catch (e) {
      if (!mounted) return;
      showYunxSnackBar(
        context,
        e.message == '密码错误，解密失败' ? e.message : '导入失败：${e.message}',
      );
    } catch (e) {
      if (!mounted) return;
      showYunxSnackBar(context, '导入失败：$e');
    }
  }
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({required this.title, required this.value});

  final String title;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(title)),
        Text(
          '$value 线程',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Group {
  const _Group(this.title, this.items);

  final String title;
  final List<_Item> items;
}

class _Item {
  const _Item({
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.switchValue,
    this.onSwitch,
    this.onTap,
    this.openPage,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final bool? switchValue;
  final ValueChanged<bool>? onSwitch;
  final VoidCallback? onTap;
  final Widget Function(BuildContext context, VoidCallback close)? openPage;
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group});

  final _Group group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shape = AppShapes.of(context).large;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: shape),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < group.items.length; i++) ...[
            if (group.items[i].openPage != null)
              YunXOpenContainer<void>(
                closedColor: theme.colorScheme.surfaceContainerLow,
                openColor: theme.colorScheme.surface,
                closedShape: const RoundedRectangleBorder(),
                closedBuilder: (context, open) => Material(
                  type: MaterialType.transparency,
                  child: _ItemTile(item: group.items[i], onTap: open),
                ),
                openBuilder: (context, action) =>
                    group.items[i].openPage!(context, () => action()),
              )
            else
              _ItemTile(item: group.items[i]),
            if (i != group.items.length - 1)
              Divider(
                height: 1,
                indent: 56,
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
          ],
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, this.onTap});

  final _Item item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final toggle = item.switchValue;

    return InkWell(
      onTap:
          onTap ??
          item.onTap ??
          (toggle == null
              ? () => showComingSoon(context, item.title)
              : () => item.onSwitch?.call(!toggle)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(item.icon, size: 22, color: scheme.onSurfaceVariant),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title, style: theme.textTheme.bodyLarge),
                  if (item.subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (toggle != null)
              Switch(value: toggle, onChanged: item.onSwitch)
            else ...[
              if (item.value != null)
                Text(
                  item.value!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
