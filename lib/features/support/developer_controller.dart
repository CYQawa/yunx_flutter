/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/foundation.dart';

import '../../data/developer/developer_api.dart';
import '../../data/developer/developer_fallback.dart';
import '../../data/developer/developer_models.dart';

/// 支持开发者页的列表状态。列表很小，不做分页。
class DeveloperController extends ChangeNotifier {
  DeveloperController({DeveloperApi? api}) : _api = api ?? DeveloperApi();

  final DeveloperApi _api;

  List<Developer> _items = const [];
  bool _loading = false;
  bool _refreshing = false;
  bool _usingFallback = false;
  String? _error;
  bool _disposed = false;

  List<Developer> get items => _items;
  bool get loading => _loading;
  bool get refreshing => _refreshing;
  bool get usingFallback => _usingFallback;
  String? get error => _error;

  Future<void> ensureLoaded() async {
    if (_items.isNotEmpty || _loading || _refreshing || _error != null) return;
    await _load(force: false);
  }

  Future<void> refresh() => _load(force: true);

  Future<void> _load({required bool force}) async {
    if (_loading || _refreshing) return;
    if (force) {
      _refreshing = true;
    } else {
      _loading = true;
    }
    _error = null;
    _notify();
    try {
      final items = await _api.fetchDevelopers(force: force);
      _items = items;
      _usingFallback = false;
      _error = null;
    } catch (error) {
      _error = _message(error);
      // 首次请求就失败（没有上一次成功的缓存）时用内置列表兜底，
      // 至少让用户能看到开发者信息与赞赏码。
      if (_items.isEmpty && developerFallback.isNotEmpty) {
        _items = developerFallback;
        _usingFallback = true;
      }
    } finally {
      _loading = false;
      _refreshing = false;
      _notify();
    }
  }

  String _message(Object error) {
    final text = '$error';
    return text.startsWith('Exception: ')
        ? text.substring('Exception: '.length)
        : text;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
