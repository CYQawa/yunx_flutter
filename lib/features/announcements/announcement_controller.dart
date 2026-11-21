/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/widgets.dart';

import '../../data/announcement/announcement_api.dart';
import '../../data/announcement/announcement_models.dart';
import '../../data/announcement/announcement_read_store.dart';
import '../../data/db/app_database.dart';

/// 公告列表、详情缓存、未读记录和启动弹窗的唯一状态源。
class AnnouncementController extends ChangeNotifier {
  AnnouncementController({
    required AppDatabase database,
    AnnouncementApi? api,
    AnnouncementReadStore? readStore,
  }) : _api = api ?? AnnouncementApi(),
       _readStore = readStore ?? AnnouncementReadStore(database);

  final AnnouncementApi _api;
  final AnnouncementReadStore _readStore;

  bool _disposed = false;

  final List<Announcement> _items = [];
  final Map<String, Announcement> _detailCache = {};
  Set<String> _readIds = <String>{};

  bool _started = false;
  bool _loading = false;
  bool _refreshing = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _page = 1;
  String? _error;
  Announcement? _popup;

  List<Announcement> get items => List.unmodifiable(_items);
  Set<String> get readIds => Set.unmodifiable(_readIds);
  bool get loading => _loading;
  bool get refreshing => _refreshing;
  bool get loadingMore => _loadingMore;
  bool get hasMore => _hasMore;
  String? get error => _error;
  Announcement? get popup => _popup;

  int get unreadCount => _items
      .where((item) => item.id.isNotEmpty && !_readIds.contains(item.id))
      .length;

  bool isRead(String id) => _readIds.contains(id);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// 启动时只调用一次：加载本地已读，再静默检查第一页和启动弹窗。
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _readIds = await _readStore.load();
    _notify();
    await _checkStartup();
  }

  Future<void> ensureLoaded() async {
    if (_items.isNotEmpty || _loading || _refreshing || _error != null) return;
    await _loadFirstPage();
  }

  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    _error = null;
    _notify();
    try {
      final page = await _api.fetchPage(page: 1);
      _items
        ..clear()
        ..addAll(page.list);
      _page = page.page <= 0 ? 1 : page.page;
      _hasMore = page.hasMore;
      _detailCache.clear();
      _loading = false;
      _error = null;
      _popup = null;
    } catch (error) {
      _error = _message(error);
    } finally {
      _refreshing = false;
      _notify();
    }
  }

  Future<void> loadMore() async {
    if (_loadingMore || !_hasMore) return;
    _loadingMore = true;
    _notify();
    try {
      final page = await _api.fetchPage(page: _page + 1);
      final known = _items.map((item) => item.id).toSet();
      for (final item in page.list) {
        if (item.id.isNotEmpty && known.add(item.id)) _items.add(item);
      }
      _page = page.page <= 0 ? _page + 1 : page.page;
      _hasMore = page.hasMore;
    } catch (error) {
      _error = _message(error);
    } finally {
      _loadingMore = false;
      _notify();
    }
  }

  Future<Announcement> loadDetail(String id) async {
    final cached = _detailCache[id];
    if (cached != null) return cached;
    final detail = await _api.fetchDetail(id);
    _detailCache[id] = detail;
    _replaceItem(detail);
    await _markReadInternal(id);
    _notify();
    return detail;
  }

  Future<Announcement> refreshDetail(String id) async {
    final detail = await _api.fetchDetail(id);
    _detailCache[id] = detail;
    _replaceItem(detail);
    await _markReadInternal(id);
    _notify();
    return detail;
  }

  Future<void> markRead(String id) async {
    if (await _markReadInternal(id)) _notify();
  }

  Future<int> markAllRead() async {
    final added = await _readStore.markAllRead(
      _items.map((item) => item.id),
      _readIds,
    );
    _popup = null;
    if (added > 0) _notify();
    return added;
  }

  /// 关闭启动弹窗时调用。无论用户点详情还是知道了，都标记为已读。
  Future<void> consumePopup() async {
    final popup = _popup;
    if (popup == null) return;
    _popup = null;
    await _markReadInternal(popup.id);
    _notify();
  }

  Future<void> _checkStartup() async {
    try {
      final page = await _api.fetchPage(page: 1);
      if (_items.isEmpty) {
        _items.addAll(page.list);
        _page = page.page <= 0 ? 1 : page.page;
        _hasMore = page.hasMore;
      }
      _popup = _pickPopup(page.list);
    } catch (_) {
      // 启动检查失败静默处理，不打扰用户；进入公告页时再显示错误。
    }
    _notify();
  }

  Announcement? _pickPopup(List<Announcement> list) {
    final unread = list
        .where((item) => item.id.isNotEmpty && !_readIds.contains(item.id))
        .toList();
    if (unread.isEmpty) return null;
    for (final item in unread) {
      if (item.isPinned) return item;
    }
    unread.sort((a, b) {
      final left = a.effectiveTime?.millisecondsSinceEpoch ?? 0;
      final right = b.effectiveTime?.millisecondsSinceEpoch ?? 0;
      return right.compareTo(left);
    });
    return unread.first;
  }

  Future<void> _loadFirstPage() async {
    _loading = true;
    _error = null;
    _notify();
    try {
      final page = await _api.fetchPage(page: 1);
      _items
        ..clear()
        ..addAll(page.list);
      _page = page.page <= 0 ? 1 : page.page;
      _hasMore = page.hasMore;
    } catch (error) {
      _error = _message(error);
    } finally {
      _loading = false;
      _notify();
    }
  }

  Future<bool> _markReadInternal(String id) async {
    if (id.isEmpty) return false;
    final added = await _readStore.markRead(id, _readIds);
    return added;
  }

  void _replaceItem(Announcement detail) {
    final index = _items.indexWhere((item) => item.id == detail.id);
    if (index >= 0) _items[index] = detail;
  }

  String _message(Object error) =>
      error is AnnouncementException ? error.message : error.toString();
}

/// 把公告控制器放在 AppShell 之上，TopBar 和公告页面都从这里取状态。
class AnnouncementScope extends InheritedNotifier<AnnouncementController> {
  const AnnouncementScope({
    super.key,
    required AnnouncementController controller,
    required super.child,
  }) : super(notifier: controller);

  static AnnouncementController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AnnouncementScope>()?.notifier;

  static AnnouncementController of(BuildContext context) {
    final value = maybeOf(context);
    assert(value != null, 'AnnouncementScope not found in context');
    return value!;
  }
}
