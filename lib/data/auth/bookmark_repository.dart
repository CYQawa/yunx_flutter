/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:drift/drift.dart';

import '../db/app_database.dart';

class Bookmark {
  const Bookmark({
    required this.id,
    required this.link,
    required this.title,
    required this.platform,
    required this.pwd,
    required this.category,
    required this.homePinned,
    required this.homeLabel,
    required this.createTime,
  });

  final int id;
  final String link;
  final String title;
  final String platform;
  final String pwd;
  final String category;
  final bool homePinned;
  final String homeLabel;
  final DateTime createTime;

  String get displayTitle => title.isNotEmpty ? title : link;
}

class BookmarkRepository {
  BookmarkRepository(this._db);

  final AppDatabase _db;

  static const categories = ['未分类', '视频', '文档', '软件', '音乐', '图片', '压缩包', '其他'];

  static Bookmark _toModel(BookmarkRow row) => Bookmark(
    id: row.id,
    link: row.link,
    title: row.title,
    platform: row.platform,
    pwd: row.pwd,
    category: row.category,
    homePinned: row.homePinned,
    homeLabel: row.homeLabel,
    createTime: DateTime.fromMillisecondsSinceEpoch(row.createTime),
  );

  Future<List<Bookmark>> all() async {
    final rows =
        await (_db.select(_db.bookmarks)..orderBy([
              (t) => OrderingTerm(
                expression: t.createTime,
                mode: OrderingMode.desc,
              ),
            ]))
            .get();
    return rows.map(_toModel).toList();
  }

  Future<List<Bookmark>> homePinned() async {
    final rows =
        await (_db.select(_db.bookmarks)
              ..where((t) => t.homePinned.equals(true))
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.createTime,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();
    return rows.map(_toModel).toList();
  }

  Future<int> insert({
    required String link,
    String title = '',
    String platform = '',
    String pwd = '',
    String category = '未分类',
  }) {
    return _db
        .into(_db.bookmarks)
        .insert(
          BookmarksCompanion.insert(
            link: link,
            title: Value(title),
            platform: Value(platform),
            pwd: Value(pwd),
            category: Value(category.isEmpty ? '未分类' : category),
            createTime: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<void> delete(int id) =>
      (_db.delete(_db.bookmarks)..where((t) => t.id.equals(id))).go();

  Future<void> setCategory(int id, String category) =>
      (_db.update(_db.bookmarks)..where((t) => t.id.equals(id))).write(
        BookmarksCompanion(category: Value(category)),
      );

  /// 编辑收藏的完整信息。
  ///
  /// [homeLabel] 只在主页快捷方式里展示，没有开启主页置顶也不会丢失。
  Future<void> update(
    int id, {
    required String link,
    required String title,
    required String platform,
    required String pwd,
    required String category,
    required String homeLabel,
  }) {
    final normalizedCategory = category.trim().isEmpty
        ? '未分类'
        : category.trim();
    return (_db.update(_db.bookmarks)..where((t) => t.id.equals(id))).write(
      BookmarksCompanion(
        link: Value(link.trim()),
        title: Value(title.trim()),
        platform: Value(platform.trim()),
        pwd: Value(pwd.trim()),
        category: Value(normalizedCategory),
        homeLabel: Value(homeLabel.trim()),
      ),
    );
  }

  Future<void> setHomePinned(int id, bool pinned) =>
      (_db.update(_db.bookmarks)..where((t) => t.id.equals(id))).write(
        BookmarksCompanion(homePinned: Value(pinned)),
      );
}
