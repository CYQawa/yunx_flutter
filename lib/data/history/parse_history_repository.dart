/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../network/share_platform.dart';
import '../network/video/video_link_parser.dart';
import '../network/video/video_models.dart';

/// 解析记录类型。
enum ParseHistoryKind {
  video('video', '视频'),
  share('share', '网盘');

  const ParseHistoryKind(this.storageValue, this.label);

  final String storageValue;
  final String label;

  static ParseHistoryKind fromStorage(String value) {
    for (final kind in values) {
      if (kind.storageValue == value) return kind;
    }
    return share;
  }
}

/// 一条成功解析记录。
///
/// 这是本机快照：平台链接可能过期，但标题、封面和统计仍可用于回顾与再次解析。
class ParseHistoryEntry {
  const ParseHistoryEntry({
    required this.id,
    required this.kind,
    required this.platformId,
    required this.platformName,
    required this.title,
    required this.link,
    required this.pwd,
    required this.author,
    required this.cover,
    required this.detail,
    required this.createTime,
  });

  final int id;
  final ParseHistoryKind kind;
  final String platformId;
  final String platformName;
  final String title;
  final String link;
  final String pwd;
  final String author;
  final String cover;
  final String detail;
  final DateTime createTime;

  bool get isVideo => kind == ParseHistoryKind.video;

  String get displayTitle {
    final value = title.trim();
    return value.isEmpty ? link.trim() : value;
  }
}

/// 解析历史仓库。
///
/// 原版没有历史记录，这里按本地优先实现：只存展示快照与原始链接，不存
/// Cookie / 请求头等敏感凭证。同一作品或分享按 `identity` 合并，列表最多
/// 保留 [maxEntries] 条。
class ParseHistoryRepository {
  ParseHistoryRepository(this._db);

  final AppDatabase _db;

  static const int maxEntries = 200;

  static ParseHistoryEntry _toModel(ParseHistoryRow row) {
    return ParseHistoryEntry(
      id: row.id,
      kind: ParseHistoryKind.fromStorage(row.kind),
      platformId: row.platformId,
      platformName: row.platformName,
      title: row.title,
      link: row.link,
      pwd: row.pwd,
      author: row.author,
      cover: row.cover,
      detail: row.detail,
      createTime: DateTime.fromMillisecondsSinceEpoch(row.createTime),
    );
  }

  Future<List<ParseHistoryEntry>> all({ParseHistoryKind? kind}) async {
    final query = _db.select(_db.parseHistoryEntries);
    if (kind != null) {
      query.where((t) => t.kind.equals(kind.storageValue));
    }
    query.orderBy([
      (t) => OrderingTerm(expression: t.createTime, mode: OrderingMode.desc),
      (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc),
    ]);
    final rows = await query.get();
    return rows.map(_toModel).toList();
  }

  /// 视频解析成功后记录；同一个作品再次解析只刷新时间和最新快照。
  Future<void> recordVideo({
    required VideoParseResult result,
    required DetectedVideoLink detected,
  }) {
    final link = result.url.trim().isNotEmpty
        ? result.url.trim()
        : detected.url.trim();
    final authorName = result.author.trim();
    final authorId = result.authorId.trim();
    final author = authorId.isEmpty
        ? authorName
        : (authorName.isEmpty ? '@$authorId' : '$authorName @$authorId');
    return _record(
      identity:
          'video:${result.platform.id}:${link.isEmpty ? detected.id : link}',
      kind: ParseHistoryKind.video,
      platformId: result.platform.id,
      platformName: result.platform.displayName,
      title: result.displayTitle,
      link: link,
      author: author,
      cover: result.cover.trim(),
      detail: _videoDetail(result),
    );
  }

  /// 网盘分享列表加载成功后记录。
  Future<void> recordShare({
    required SharePlatform platform,
    required String shareId,
    required String title,
    required String link,
    String pwd = '',
    int fileCount = 0,
  }) {
    final normalizedLink = link.trim();
    final identity = shareId.trim().isNotEmpty
        ? 'share:${platform.name}:${shareId.trim()}'
        : 'share:${platform.name}:$normalizedLink';
    return _record(
      identity: identity,
      kind: ParseHistoryKind.share,
      platformId: platform.name,
      platformName: platform.displayName,
      title: title.trim().isEmpty ? '${platform.displayName}分享' : title.trim(),
      link: normalizedLink,
      pwd: pwd,
      detail: fileCount > 0 ? '$fileCount 项文件' : '分享链接',
    );
  }

  Future<void> delete(int id) =>
      (_db.delete(_db.parseHistoryEntries)..where((t) => t.id.equals(id))).go();

  Future<void> clear() => _db.delete(_db.parseHistoryEntries).go();

  Future<void> _record({
    required String identity,
    required ParseHistoryKind kind,
    required String platformId,
    required String platformName,
    required String title,
    required String link,
    String pwd = '',
    String author = '',
    String cover = '',
    String detail = '',
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction(() async {
      final existing =
          await (_db.select(_db.parseHistoryEntries)
                ..where((t) => t.identity.equals(identity))
                ..limit(1))
              .getSingleOrNull();

      if (existing == null) {
        await _db
            .into(_db.parseHistoryEntries)
            .insert(
              ParseHistoryEntriesCompanion.insert(
                identity: identity,
                kind: kind.storageValue,
                platformId: Value(platformId),
                platformName: Value(platformName),
                title: Value(title.trim()),
                link: link.trim(),
                pwd: Value(pwd.trim()),
                author: Value(author.trim()),
                cover: Value(cover.trim()),
                detail: Value(detail.trim()),
                createTime: now,
              ),
            );
      } else {
        await (_db.update(
          _db.parseHistoryEntries,
        )..where((t) => t.id.equals(existing.id))).write(
          ParseHistoryEntriesCompanion(
            platformId: Value(platformId),
            platformName: Value(platformName),
            title: Value(title.trim().isEmpty ? existing.title : title.trim()),
            link: Value(link.trim().isEmpty ? existing.link : link.trim()),
            pwd: Value(pwd.trim().isEmpty ? existing.pwd : pwd.trim()),
            author: Value(
              author.trim().isEmpty ? existing.author : author.trim(),
            ),
            cover: Value(cover.trim().isEmpty ? existing.cover : cover.trim()),
            detail: Value(
              detail.trim().isEmpty ? existing.detail : detail.trim(),
            ),
            createTime: Value(now),
          ),
        );
      }
      await _trim();
    });
  }

  /// 超出上限时只删最旧的溢出记录，一次最多清理 1000 条。
  Future<void> _trim() async {
    final stale =
        await (_db.select(_db.parseHistoryEntries)
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.createTime,
                  mode: OrderingMode.desc,
                ),
                (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc),
              ])
              ..limit(1000, offset: maxEntries))
            .get();
    if (stale.isEmpty) return;
    final ids = stale.map((row) => row.id).toList();
    await (_db.delete(
      _db.parseHistoryEntries,
    )..where((t) => t.id.isIn(ids))).go();
  }

  static String _videoDetail(VideoParseResult result) {
    final parts = <String>[
      if (result.videoCount > 0) '${result.videoCount} 个视频',
      if (result.imageCount > 0) '${result.imageCount} 张图片',
      if (result.audioCount > 0) '${result.audioCount} 个音频',
    ];
    return parts.isEmpty ? '解析完成' : parts.join(' · ');
  }
}
