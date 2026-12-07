/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/developer/developer_models.dart';
import '../../data/system/gallery_saver.dart';
import '../../ui/snackbar.dart';
import '../../ui/transitions/yunx_open_container.dart';
import 'developer_widgets.dart';

/// 单个开发者详情：头像、简介、可放大的赞赏码，以及 Android 保存到相册。
class DeveloperDetailPage extends StatefulWidget {
  const DeveloperDetailPage({
    super.key,
    required this.developer,
    this.gallerySaver = const GallerySaver(),
    this.gallerySupported,
  });

  final Developer developer;
  final GallerySaver gallerySaver;

  /// 测试可覆盖；null 时按当前平台判断（仅 Android 显示保存按钮）。
  final bool? gallerySupported;

  @override
  State<DeveloperDetailPage> createState() => _DeveloperDetailPageState();
}

class _DeveloperDetailPageState extends State<DeveloperDetailPage> {
  bool _saving = false;

  Future<void> _saveToGallery() async {
    if (_saving) return;
    setState(() => _saving = true);
    final result = await widget.gallerySaver.saveImageFromUrl(
      url: widget.developer.qrImage,
      developerName: widget.developer.displayName,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result.status) {
      case GallerySaveStatus.saved:
        showYunxSnackBar(context, '已保存到相册');
        break;
      case GallerySaveStatus.permissionRequired:
        showYunxSnackBar(context, '需要存储权限才能保存，请允许后重试');
        break;
      case GallerySaveStatus.failed:
        showYunxSnackBar(context, result.message ?? '保存到相册失败');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final developer = widget.developer;
    final gallerySupported =
        widget.gallerySupported ??
        Theme.of(context).platform == TargetPlatform.android;
    return Scaffold(
      appBar: AppBar(title: const Text('开发者详情')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _DeveloperHeader(developer: developer),
          const SizedBox(height: 20),
          _QrCard(
            developer: developer,
            saving: _saving,
            gallerySupported: gallerySupported,
            onSave: _saveToGallery,
          ),
          const SizedBox(height: 20),
          const DeveloperComplianceNote(),
        ],
      ),
    );
  }
}

class _DeveloperHeader extends StatelessWidget {
  const _DeveloperHeader({required this.developer});

  final Developer developer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 26),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: shapes.extraLarge,
      ),
      child: Column(
        children: [
          DeveloperAvatar(
            name: developer.displayName,
            avatarUrl: developer.avatarUrl,
            size: 88,
          ),
          const SizedBox(height: 14),
          Text(
            developer.displayName,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (developer.bio.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              developer.bio,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.55,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QrCard extends StatelessWidget {
  const _QrCard({
    required this.developer,
    required this.saving,
    required this.gallerySupported,
    required this.onSave,
  });

  final Developer developer;
  final bool saving;
  final bool gallerySupported;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: shapes.largeIncreased),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.qr_code_2, size: 21, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  '赞赏码',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  '点击放大',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            YunXOpenContainer<void>(
              closedColor: Colors.transparent,
              openColor: Colors.black,
              closedShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              closedBuilder: (context, open) => Semantics(
                button: true,
                label: '${developer.displayName}的赞赏码，点击放大',
                child: GestureDetector(
                  key: const ValueKey('developer-qr'),
                  onTap: open,
                  child: _QrPanel(url: developer.qrImage),
                ),
              ),
              openBuilder: (context, action) => _QrViewer(developer: developer),
            ),
            if (gallerySupported) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: saving ? null : onSave,
                  icon: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_outlined, size: 20),
                  label: Text(saving ? '正在保存…' : '保存到相册'),
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: Text(
                  '图片仅保存在本机相册',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _QrPanel extends StatelessWidget {
  const _QrPanel({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: AspectRatio(aspectRatio: 1, child: _QrImage(url: url)),
    );
  }
}

class _QrImage extends StatelessWidget {
  const _QrImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: BoxFit.contain,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (context, error, stack) => const ColoredBox(
        color: Colors.white,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.broken_image_outlined,
                size: 34,
                color: Colors.black45,
              ),
              SizedBox(height: 8),
              Text(
                '赞赏码加载失败',
                style: TextStyle(color: Colors.black54, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return const ColoredBox(
          color: Colors.white,
          child: Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          ),
        );
      },
    );
  }
}

class _QrViewer extends StatelessWidget {
  const _QrViewer({required this.developer});

  final Developer developer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final side = math.max(
                  120.0,
                  math.min(constraints.maxWidth, constraints.maxHeight) - 40,
                );
                return InteractiveViewer(
                  minScale: 1,
                  maxScale: 6,
                  child: Center(
                    child: SizedBox(
                      width: side,
                      height: side,
                      child: _QrPanel(url: developer.qrImage),
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  '${developer.displayName} · 双指缩放',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
