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
import '../../core/constants.dart';
import '../../data/network/share_platform.dart';
import '../../data/settings/app_settings.dart';
import '../../data/system/open_url.dart';

/// 关于页。按 Kotlin AboutScreen.kt 的卡片、间距和字号逐项对齐。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key, this.onClose, this.onPreviewOnboarding});

  final VoidCallback? onClose;
  final VoidCallback? onPreviewOnboarding;

  static const _videos = <(String, String)>[
    ('抖音', 'assets/platforms/logo_douyin.png'),
    ('快手', 'assets/platforms/logo_kuaishou.png'),
    ('微博', 'assets/platforms/logo_weibo.png'),
    ('AcFun', 'assets/platforms/logo_acfun.png'),
    ('小红书', 'assets/platforms/logo_xhs.png'),
    ('哔哩哔哩', 'assets/platforms/logo_bilibili.png'),
    ('Pixiv', 'assets/platforms/logo_pixiv.png'),
  ];

  static const _features = <(String, String)>[
    ('网盘分享解析', '夸克 / UC / 迅雷 / 百度 / 139 / 123 / 115 / 光鸭 / 蓝奏云 / 蓝奏云优享版 直链识别'),
    (
      '视频链接解析',
      '抖音 / 快手 / 微博 / AcFun 免登录；小红书需登录后解析；哔哩哔哩登录后画质更高，Pixiv 未登录只能解析部分公开作品、粘贴浏览器 Cookie 后可解析全部作品',
    ),
    ('在线预览与播放', '图片 / 文本在线查看；视频 / 音频使用内置播放器，支持进度、倍速、音量、全屏与 HLS'),
    ('多格式播放', '基于 media_kit / libmpv，自动带上 Referer、User-Agent、Cookie 等请求头'),
    ('高速分片下载', '多线程并发 + 断点续传，充分利用带宽'),
    ('取链即删', '转存后立即清理，不留残留'),
    ('凭证本地化', 'Cookie 加密落库，仅存本机'),
  ];

  static const _techStack = [
    'Flutter',
    'Dart',
    'Material 3',
    'Drift',
    'Dio',
    'Gopeed',
    'WebView',
    'media_kit',
    'AGPL-3.0',
  ];

  static String _logoOf(SharePlatform platform) {
    return switch (platform) {
      SharePlatform.quark => 'assets/platforms/logo_quark.png',
      SharePlatform.uc => 'assets/platforms/logo_uc.png',
      SharePlatform.xunlei => 'assets/platforms/logo_xunlei.png',
      SharePlatform.baidu => 'assets/platforms/logo_baidu.png',
      SharePlatform.c139 => 'assets/platforms/logo_c139.png',
      SharePlatform.pan123 => 'assets/platforms/logo_123pan.png',
      SharePlatform.pan115 => 'assets/platforms/logo_pan115.png',
      SharePlatform.guangya => 'assets/platforms/logo_guangya.png',
      SharePlatform.ilanzou => 'assets/platforms/logo_ilanzou.png',
      SharePlatform.lanzou => 'assets/platforms/logo_lanzou.png',
      SharePlatform.github => 'assets/platforms/logo_github.png',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = AppSettingsScope.maybeOf(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('关于云析'),
        leading: onClose == null ? null : BackButton(onPressed: onClose),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          _Header(theme: theme),
          const SizedBox(height: 16),
          _SectionCard(
            icon: Icons.cloud_outlined,
            title: '应用简介',
            child: Text(
              '云析（YunX）是一款网盘 / 视频分享链接解析与高速下载工具。粘贴链接即可：网盘分享能浏览内容并高速下载，视频链接能解析出直链与原图，图片 / 视频 / 音频都支持在线预览播放。',
              style: theme.textTheme.bodyMedium?.copyWith(height: 22 / 14),
            ),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            icon: Icons.storage_outlined,
            title: '支持平台',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PlatformGroup(
                  label: '网盘',
                  children: [
                    for (final platform in SharePlatform.values)
                      if (platform != SharePlatform.github)
                        _PlatformChip(
                          logo: _logoOf(platform),
                          name: platform.displayName,
                        ),
                  ],
                ),
                const SizedBox(height: 12),
                _PlatformGroup(
                  label: '视频解析',
                  children: [
                    for (final (name, logo) in _videos)
                      _PlatformChip(logo: logo, name: name),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            icon: Icons.check_circle_outline,
            title: '功能特性',
            child: Column(
              children: [
                for (var i = 0; i < _features.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _FeatureRow(
                    title: _features[i].$1,
                    description: _features[i].$2,
                    color: scheme.primary,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            icon: Icons.code,
            title: '技术栈',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final item in _techStack) _TechChip(label: item)],
            ),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            icon: Icons.shield_outlined,
            title: '免责声明',
            child: Text(
              '本应用仅供个人学习与技术交流使用，请勿用于任何商业用途。下载内容版权归原作者所有，请于下载后 24 小时内删除。使用本应用产生的任何后果由使用者自行承担。',
              style: theme.textTheme.bodyMedium?.copyWith(height: 22 / 14),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '本项目基于 GNU AGPL-3.0 协议开源',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          _ActionCard(
            icon: Icons.info_outline,
            title: '重新预览欢迎界面',
            description: '重新展示首次启动引导页',
            onTap: () {
              if (onPreviewOnboarding != null) {
                onPreviewOnboarding!();
              } else {
                unawaited(settings?.setOnboardingShown(false));
              }
            },
          ),
          const SizedBox(height: 12),
          _ActionCard(
            icon: Icons.code,
            title: '开源仓库',
            description: 'github.com/CYQawa/YunX',
            trailing: Icon(Icons.open_in_new, size: 18, color: scheme.primary),
            onTap: () =>
                unawaited(openExternalUrl('https://github.com/CYQawa/YunX')),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '云析 v${AppInfo.version} · Made with ❤ and deepseek',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Column(
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [scheme.primary, scheme.tertiary],
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                'assets/icon/app_icon.png',
                width: 88,
                height: 88,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '云析',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'YunX · v${AppInfo.version} (${AppInfo.buildNumber})',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '网盘 / 视频链接解析与高速下载',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: AppShapes.of(context).large),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _PlatformGroup extends StatelessWidget {
  const _PlatformGroup({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: children),
      ],
    );
  }
}

class _PlatformChip extends StatelessWidget {
  const _PlatformChip({required this.logo, required this.name});

  final String logo;
  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.secondaryContainer,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(logo, width: 17, height: 17, fit: BoxFit.contain),
            const SizedBox(width: 7),
            Text(
              name,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSecondaryContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.title,
    required this.description,
    required this.color,
  });

  final String title;
  final String description;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TechChip extends StatelessWidget {
  const _TechChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label, style: theme.textTheme.labelSmall),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: AppShapes.of(context).medium),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              trailing ??
                  Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
