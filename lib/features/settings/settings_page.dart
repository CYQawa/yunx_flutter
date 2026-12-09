/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/navigation/app_top_bar.dart';
import '../../app/navigation/main_tab.dart';
import '../../app/theme/app_shapes.dart';
import '../../core/constants.dart';
import '../../core/platform.dart';
import '../../data/auth/account_repository.dart';
import '../../data/backup/auth_backup_service.dart';
import '../../data/download/download_storage.dart';
import '../../data/log/app_log.dart';
import '../../data/network/network_tls.dart';
import '../../data/system/open_url.dart';
import '../../data/settings/app_settings.dart';
import '../../ui/coming_soon.dart';
import '../../ui/section_label.dart';
import '../../ui/snackbar.dart';
import '../../ui/transitions/yunx_open_container.dart';
import '../support/support_developers_page.dart';
import 'about_page.dart';
import 'auth_backup_dialogs.dart';
import 'download_settings_page.dart';
import 'download_threads_page.dart';
import 'link_open_page.dart';
import 'log_page.dart';
import 'theme_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    this.repository,
    this.onAuthImported,
    this.onCrashTest,
  });

  final AccountRepository? repository;

  /// 认证导入完成后通知外层刷新网盘账号数据。
  final VoidCallback? onAuthImported;

  /// 测试用：替代真实的主动崩溃。
  final Future<void> Function()? onCrashTest;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.maybeOf(context);
    final thumbnails = settings?.cloudThumbnails ?? true;
    final desktop = AppPlatform.isDesktop;
    final groups = <_Group>[
      _Group('下载', [
        _Item(
          icon: Icons.grain,
          title: '下载线程',
          subtitle: '按平台设置并发分片数',
          value: '${settings?.downloadThreads ?? 8} 线程',
          openPage: (context, close) => DownloadThreadsPage(onClose: close),
        ),
        _Item(
          icon: Icons.folder_outlined,
          title: '下载目录',
          subtitle: settings?.hasCustomDownloadDirectory ?? false
              ? (desktop ? '文件保存到自定义文件夹' : '下载完成后保存到自定义文件夹')
              : (desktop ? '文件保存到系统「下载」文件夹' : '文件保存到系统 Download 目录'),
          value: (settings?.hasCustomDownloadDirectory ?? false)
              ? settings?.downloadDirectoryName ?? 'Download'
              : (desktop ? '系统下载文件夹' : 'Download'),
          onTap: _pickDownloadDirectory,
        ),
        _Item(
          icon: Icons.tune,
          title: '其他下载设置',
          subtitle: desktop ? '并发任务与下载引擎诊断' : '并发任务、通知与后台下载',
          openPage: (context, close) => DownloadSettingsPage(onClose: close),
        ),
      ]),
      _Group('外观', [
        _Item(
          icon: Icons.palette_outlined,
          title: '主题与外观',
          subtitle: desktop ? '主题色与深色模式' : '主题色、动态色彩与深色模式',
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
        if (!desktop) ...[
          _Item(icon: Icons.system_update_alt, title: '检查更新'),
          _Item(icon: Icons.wifi_outlined, title: '网络与更新'),
        ],
        _Item(
          icon: Icons.visibility_off_outlined,
          title: '隐藏未登录网盘',
          subtitle: (settings?.hideUnloggedDrives ?? false)
              ? '网盘页只显示已登录的平台'
              : '网盘页显示全部平台，未登录的也可直接点按登录',
          switchValue: settings?.hideUnloggedDrives ?? false,
          onSwitch: settings == null
              ? null
              : (v) => unawaited(settings.setHideUnloggedDrives(v)),
        ),
        _Item(
          icon: Icons.article_outlined,
          title: '运行日志',
          subtitle: '查看崩溃记录与应用运行日志',
          openPage: (context, close) => LogPage(onClose: close),
        ),
      ]),
      if (desktop)
        _Group('Windows', [
          _Item(
            icon: Icons.folder_open_outlined,
            title: '打开下载文件夹',
            subtitle: '在资源管理器中打开当前保存位置',
            onTap: () => unawaited(_openDownloadFolder(settings)),
          ),
          _Item(
            icon: Icons.description_outlined,
            title: '打开日志文件夹',
            subtitle: '查看本地运行日志与崩溃记录',
            onTap: () => unawaited(_openLogFolder()),
          ),
          _Item(
            icon: Icons.notifications_active_outlined,
            title: '完成后打开文件夹',
            subtitle: (settings?.openFolderAfterDownload ?? false)
                ? '下载完成后在资源管理器中定位文件'
                : '已关闭，下载完成后停在下载页',
            switchValue: settings?.openFolderAfterDownload ?? false,
            onSwitch: settings == null
                ? null
                : (v) => unawaited(settings.setOpenFolderAfterDownload(v)),
          ),
        ]),
      if (!desktop)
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
      if (!desktop)
        _Group('链接唤起', [
          _Item(
            icon: Icons.link_outlined,
            title: '链接打开',
            subtitle: '管理哪些链接可以由云析直接打开和解析',
            openPage: (context, close) => LinkOpenPage(onClose: close),
          ),
        ]),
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
          onLongPress: _showHiddenDebugDialog,
        ),
        _Item(
          icon: Icons.favorite_border,
          title: '支持开发者',
          subtitle: '参与云析开发的小伙伴',
          openPage: (context, close) => SupportDevelopersPage(onClose: close),
        ),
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

  Future<void> _showHiddenDebugDialog() async {
    final settings = AppSettingsScope.maybeOf(context);
    var ignoreSsl = settings?.ignoreSslCert ?? NetworkTls.allowBadCertificates;
    final run = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          icon: const Icon(Icons.bug_report_outlined),
          title: const Text('隐藏调试'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.shield_outlined),
                  title: const Text('忽略 SSL 证书'),
                  subtitle: Text(
                    ignoreSsl
                        ? '已开启：API、上传、预览与下载请求接受自签名证书，仅用于抓包调试'
                        : '开启后 API、上传、预览与下载请求不再校验证书',
                  ),
                  value: ignoreSsl,
                  onChanged: settings == null
                      ? null
                      : (value) async {
                          setDialogState(() => ignoreSsl = value);
                          await settings.setIgnoreSslCert(value);
                        },
                ),
                const SizedBox(height: 8),
                Text(
                  '以下操作会先写入测试日志，然后立即强制退出应用，仅用于验证崩溃捕获。'
                  '重启后请到「设置 → 运行日志」查看测试标记与崩溃记录。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('测试崩溃捕获'),
            ),
          ],
        ),
      ),
    );
    if (run != true || !mounted) return;
    final callback = widget.onCrashTest;
    if (callback != null) {
      await callback();
      return;
    }
    final error = StateError('YunX manual crash capture test');
    AppLog.instance.error(
      'MANUAL_CRASH_TEST 手动触发崩溃测试',
      error: error,
      stack: StackTrace.current,
    );
    await AppLog.instance.flush();
    if (Platform.isAndroid) {
      try {
        await const MethodChannel('yunx/system')
            .invokeMethod<void>('testCrash');
      } catch (_) {
        // 通道失败时进程没有退出，至少日志已落盘。
      }
    } else {
      exit(1);
    }
  }

  Future<void> _pickDownloadDirectory() async {
    final settings = AppSettingsScope.maybeOf(context);
    if (settings == null) return;
    final desktop = AppPlatform.isDesktop;

    Widget options(BuildContext popupContext) {
      final theme = Theme.of(popupContext);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: Text(desktop ? '系统下载文件夹' : '系统下载目录'),
            subtitle: Text(desktop ? '保存到系统「下载」文件夹' : '保存到系统 Download 文件夹'),
            trailing: !settings.hasCustomDownloadDirectory
                ? Icon(Icons.check, color: theme.colorScheme.primary)
                : null,
            onTap: () =>
                Navigator.of(popupContext).pop(_DirectoryAction.system),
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
            onTap: () => Navigator.of(popupContext).pop(_DirectoryAction.pick),
          ),
        ],
      );
    }

    final action = desktop
        ? await showDialog<_DirectoryAction>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('下载目录'),
              content: SizedBox(width: 420, child: options(dialogContext)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
              ],
            ),
          )
        : await showModalBottomSheet<_DirectoryAction>(
            context: context,
            showDragHandle: true,
            useSafeArea: true,
            builder: (sheetContext) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '下载目录',
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                  ),
                ),
                options(sheetContext),
                const SizedBox(height: 12),
              ],
            ),
          );
    if (action == null) return;
    if (action == _DirectoryAction.system) {
      await settings.clearDownloadDirectory();
      if (mounted) {
        showYunxSnackBar(context, '已恢复系统下载目录');
      }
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
      if (mounted) {
        showYunxSnackBar(context, '选择下载目录失败：$error');
      }
    }
  }

  Future<void> _openDownloadFolder(AppSettings? settings) async {
    try {
      await const DownloadStorage().openDownloadFolder(
        settings?.downloadDirectoryUri ?? '',
      );
    } catch (error) {
      if (mounted) showYunxSnackBar(context, '无法打开下载文件夹：$error');
    }
  }

  Future<void> _openLogFolder() async {
    final directory = AppLog.instance.directory;
    if (directory == null) {
      if (mounted) showYunxSnackBar(context, '日志目录暂不可用');
      return;
    }
    try {
      await const DownloadStorage().reveal(directory.path);
    } catch (error) {
      if (mounted) showYunxSnackBar(context, '无法打开日志文件夹：$error');
    }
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
      unawaited(showAuthBackupLoading(context, '正在导入认证信息…'));
      await settleAuthBackupLoading();
      final count = await service.restore(
        content: file.content,
        password: password,
      );
      if (!mounted) return;
      dismissAuthBackupLoading(context);
      widget.onAuthImported?.call();
      showYunxSnackBar(context, '已恢复 $count 个账号的认证信息');
    } on AuthBackupException catch (e) {
      if (!mounted) return;
      dismissAuthBackupLoading(context);
      showYunxSnackBar(
        context,
        e.message == '密码错误，解密失败' ? e.message : '导入失败：${e.message}',
      );
    } catch (e) {
      if (!mounted) return;
      dismissAuthBackupLoading(context);
      showYunxSnackBar(context, '导入失败：$e');
    }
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
    this.onLongPress,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final bool? switchValue;
  final ValueChanged<bool>? onSwitch;
  final VoidCallback? onTap;
  final Widget Function(BuildContext context, VoidCallback close)? openPage;
  final VoidCallback? onLongPress;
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
      onLongPress: item.onLongPress,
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

enum _DirectoryAction { system, pick }
