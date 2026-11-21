/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../../data/settings/app_settings.dart';
import '../../data/system/open_url.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const _drives = [
    '夸克网盘',
    'UC 网盘',
    '迅雷网盘',
    '百度网盘',
    '中国移动云盘',
    '123 云盘',
    '115 网盘',
    '光鸭云盘',
    '蓝奏云',
    '蓝奏云优享版',
  ];

  static const _videos = ['抖音', '快手', '微博', 'AcFun', '小红书', '哔哩哔哩', 'Pixiv'];

  static const _features = <(IconData, String, String)>[
    (
      Icons.folder_open_outlined,
      '网盘分享解析',
      '夸克 / UC / 迅雷 / 百度 / 139 / 123 / 115 / 光鸭 / 蓝奏云 / 蓝奏云优享版 直链识别',
    ),
    (
      Icons.play_circle_outline,
      '视频链接解析',
      '抖音 / 快手 / 微博 / AcFun 免登录；小红书需登录后解析；哔哩哔哩登录后画质更高，Pixiv 未登录只能解析部分公开作品、粘贴浏览器 Cookie 后可解析全部作品',
    ),
    (Icons.image_outlined, '在线预览与播放', '图片 / 视频 / 音频在线看（自动带请求头），网盘里的文本文件也能打开'),
    (Icons.merge_type, '音视频合轨', '哔哩哔哩高清是音视频分轨的，应用内部合轨，不需要额外装 ffmpeg'),
    (Icons.download_outlined, '高速分片下载', '多线程并发 + 断点续传，充分利用带宽'),
    (Icons.auto_delete_outlined, '取链即删', '转存后立即清理，不留残留'),
    (Icons.lock_outline, '凭证本地化', 'Cookie 加密落库，仅存本机'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = AppSettingsScope.maybeOf(context);

    return Scaffold(
      appBar: AppBar(title: const Text('关于云析')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _Card(
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.asset(
                    'assets/icon/app_icon.png',
                    width: 88,
                    height: 88,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '云析',
                  style: theme.textTheme.headlineSmall?.copyWith(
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
                const SizedBox(height: 6),
                Text(
                  '网盘 / 视频链接解析与高速下载',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Section(
            title: '应用简介',
            child: Text(
              '云析（YunX）是一款网盘 / 视频分享链接解析与高速下载工具。粘贴链接即可：网盘分享能浏览内容并高速下载，视频链接能解析出直链与原图，图片 / 视频 / 音频都支持在线预览播放。',
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
            ),
          ),
          const SizedBox(height: 16),
          _Section(
            title: '支持平台',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PlatformLine(label: '网盘 (${_drives.length})', items: _drives),
                const SizedBox(height: 12),
                _PlatformLine(
                  label: '视频解析 (${_videos.length})',
                  items: _videos,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Section(
            title: '功能特性',
            child: Column(
              children: [
                for (var i = 0; i < _features.length; i++) ...[
                  if (i > 0) const Divider(height: 24),
                  _FeatureRow(
                    icon: _features[i].$1,
                    title: _features[i].$2,
                    description: _features[i].$3,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Section(
            title: '技术栈',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in const [
                  'Kotlin',
                  'Jetpack Compose',
                  'Material 3',
                  'Room',
                  'OkHttp',
                  'KSP',
                  'Media3 ExoPlayer',
                  'Coil 3',
                ])
                  Chip(label: Text(item)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Section(
            title: '免责声明',
            child: Text(
              '本应用仅供个人学习与技术交流使用，请勿用于任何商业用途。下载内容版权归原作者所有，请于下载后 24 小时内删除。使用本应用产生的任何后果由使用者自行承担。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.6,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _Card(
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.replay_outlined, color: scheme.primary),
                  title: const Text('重新预览欢迎界面'),
                  subtitle: const Text('重新展示首次启动引导页'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: settings == null
                      ? null
                      : () => settings.setOnboardingShown(false),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.code, color: scheme.primary),
                  title: const Text('开源仓库'),
                  subtitle: const Text('github.com/CYQawa/YunX'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () =>
                      openExternalUrl('https://github.com/CYQawa/YunX'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            '本项目基于 GNU AGPL-3.0 协议开源',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '云析 v${AppInfo.version} · Made with ❤ and deepseek',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        _Card(child: child),
      ],
    );
  }
}

class _PlatformLine extends StatelessWidget {
  const _PlatformLine({required this.label, required this.items});

  final String label;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final item in items)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(item, style: theme.textTheme.labelSmall),
              ),
          ],
        ),
      ],
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 20, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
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
