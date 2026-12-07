/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

/// 开发者头像：没有头像或加载失败时显示名字首字。
class DeveloperAvatar extends StatelessWidget {
  const DeveloperAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    this.size = 52,
  });

  final String name;
  final String? avatarUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fallback = CircleAvatar(
      radius: size / 2,
      backgroundColor: scheme.secondaryContainer,
      child: Text(
        name.trim().isEmpty
            ? '?'
            : String.fromCharCode(name.trim().runes.first),
        style: TextStyle(
          color: scheme.onSecondaryContainer,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    final url = avatarUrl?.trim() ?? '';
    if (url.isEmpty) return fallback;
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stack) => fallback,
          loadingBuilder: (context, child, progress) =>
              progress == null ? child : fallback,
        ),
      ),
    );
  }
}

/// 赞赏合规说明，列表页与详情页共用。
class DeveloperComplianceNote extends StatelessWidget {
  const DeveloperComplianceNote({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(
        '赞赏为自愿赠与，不构成任何购买行为，也不代表获得额外功能或服务。',
        textAlign: TextAlign.center,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.5,
        ),
      ),
    );
  }
}
