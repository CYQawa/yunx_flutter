/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 支持开发者页里的一个开发者。
///
/// 字段与后端 `/api/v1/developers` 对齐；列表顺序就是后台 `sortOrder`
/// 排好的顺序，客户端不再重排。
class Developer {
  const Developer({
    required this.id,
    required this.name,
    required this.bio,
    required this.avatarUrl,
    required this.qrImage,
    required this.sortOrder,
  });

  final String id;
  final String name;
  final String bio;
  final String? avatarUrl;
  final String qrImage;
  final int sortOrder;

  String get displayName => name.trim().isEmpty ? '开发者' : name.trim();

  factory Developer.fromJson(Map<dynamic, dynamic> raw) {
    final avatar = _string(raw['avatarUrl']).trim();
    return Developer(
      id: _string(raw['id']).trim(),
      name: _string(raw['name']).trim(),
      bio: _string(raw['bio']).trim(),
      avatarUrl: avatar.isEmpty ? null : avatar,
      qrImage: _string(raw['qrImage']).trim(),
      sortOrder: _int(raw['sortOrder']),
    );
  }
}

String _string(Object? value) =>
    value is String ? value : (value?.toString() ?? '');

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(_string(value)) ?? 0;
}
