/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'announcement_time.dart';

/// 公告发布者。服务端可能只给 name，也可能完全没有 publisher。
class AnnouncementPublisher {
  const AnnouncementPublisher({required this.name, this.avatarUrl});

  final String name;
  final String? avatarUrl;

  factory AnnouncementPublisher.fromJson(dynamic raw) {
    if (raw is! Map) return const AnnouncementPublisher(name: '');
    final avatar = _string(raw['avatarUrl']);
    return AnnouncementPublisher(
      name: _string(raw['name']),
      avatarUrl: avatar.isEmpty ? null : avatar,
    );
  }
}

/// 一条公告。列表接口不带 content，详情接口才会返回完整正文。
class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.summary,
    required this.content,
    required this.coverImage,
    required this.images,
    required this.publishAt,
    required this.author,
    required this.viewCount,
    required this.publisher,
    required this.isPinned,
    required this.pinnedAt,
    required this.pinExpireAt,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String summary;
  final String? content;
  final String? coverImage;
  final List<String> images;
  final String? publishAt;
  final String author;
  final int viewCount;
  final AnnouncementPublisher publisher;
  final bool isPinned;
  final String? pinnedAt;
  final String? pinExpireAt;
  final int sortOrder;
  final String? createdAt;
  final String? updatedAt;

  /// 与 Kotlin `effectiveMillis` 同口径：优先 publishAt，缺失时回落 createdAt。
  DateTime? get effectiveTime =>
      parseAnnouncementTime(publishAt) ?? parseAnnouncementTime(createdAt);

  /// 发布者名字，缺失时回落作者。
  String get displayPublisher =>
      publisher.name.isNotEmpty ? publisher.name : author;

  factory Announcement.fromJson(Map<dynamic, dynamic> raw) {
    final cover = _string(raw['coverImage']);
    final images = <String>[];
    final rawImages = raw['images'];
    if (rawImages is List) {
      for (final item in rawImages) {
        final value = _string(item);
        if (value.isNotEmpty && !images.contains(value)) images.add(value);
      }
    }
    return Announcement(
      id: _string(raw['id']),
      title: _string(raw['title']),
      summary: _string(raw['summary']),
      content: _nullableString(raw['content']),
      coverImage: cover.isEmpty ? null : cover,
      images: images,
      publishAt: _nullableString(raw['publishAt']),
      author: _string(raw['author']),
      viewCount: _int(raw['viewCount']),
      publisher: AnnouncementPublisher.fromJson(raw['publisher']),
      isPinned: raw['isPinned'] == true,
      pinnedAt: _nullableString(raw['pinnedAt']),
      pinExpireAt: _nullableString(raw['pinExpireAt']),
      sortOrder: _int(raw['sortOrder']),
      createdAt: _nullableString(raw['createdAt']),
      updatedAt: _nullableString(raw['updatedAt']),
    );
  }
}

/// 一页公告。
class AnnouncementPage {
  const AnnouncementPage({
    required this.total,
    required this.page,
    required this.pageSize,
    required this.totalPages,
    required this.hasMore,
    required this.list,
  });

  final int total;
  final int page;
  final int pageSize;
  final int totalPages;
  final bool hasMore;
  final List<Announcement> list;

  factory AnnouncementPage.fromJson(Map<dynamic, dynamic> raw) {
    final list = <Announcement>[];
    final rawList = raw['list'];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is! Map) continue;
        final announcement = Announcement.fromJson(item);
        if (announcement.id.isNotEmpty) list.add(announcement);
      }
    }
    return AnnouncementPage(
      total: _int(raw['total']),
      page: _int(raw['page']),
      pageSize: _int(raw['pageSize']),
      totalPages: _int(raw['totalPages']),
      hasMore: raw['hasMore'] == true,
      list: list,
    );
  }
}

String _string(dynamic value) =>
    value is String ? value : (value?.toString() ?? '');

String? _nullableString(dynamic value) {
  final text = _string(value).trim();
  return text.isEmpty ? null : text;
}

int _int(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(_string(value)) ?? 0;
}
