/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 外部打开/分享进来的一条待解析文本。
class IncomingLink {
  const IncomingLink({required this.text, this.pwd = '', this.source = ''});

  final String text;
  final String pwd;

  /// Android 侧来源：link / share / process。
  final String source;

  static IncomingLink? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final text = '${raw['text'] ?? ''}'.trim();
    if (text.isEmpty) return null;
    return IncomingLink(
      text: text,
      pwd: '${raw['pwd'] ?? ''}'.trim(),
      source: '${raw['source'] ?? ''}'.trim(),
    );
  }
}

/// 解析页接收深链接的轻量队列。
///
/// AppShell 把外部链接放进来，解析页消费后自动填入输入框并解析。用队列而不是
/// 直接持有解析页 State，避免页面还没挂载时丢链接（冷启动、欢迎页期间）。
class IncomingLinkController extends ChangeNotifier {
  IncomingLink? _pending;

  bool get hasPending => _pending != null;

  void open(IncomingLink link) {
    _pending = link;
    notifyListeners();
  }

  IncomingLink? take() {
    final value = _pending;
    _pending = null;
    return value;
  }
}

/// Android 深链接 / 系统分享的 Dart 侧入口。
///
/// 原生在 Flutter 侧调用 [start] 后把启动 intent 或 `onNewIntent` 交过来；
/// 页面还没订阅时先缓存，等第一个监听者出现再补发。
class DeepLinkService {
  DeepLinkService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('yunx/deep_links');

  static final DeepLinkService instance = DeepLinkService();

  final MethodChannel _channel;
  final List<IncomingLink> _pending = <IncomingLink>[];
  bool _started = false;

  late final StreamController<IncomingLink> _controller =
      StreamController<IncomingLink>.broadcast(onListen: _flushPending);

  Stream<IncomingLink> get links => _controller.stream;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _channel.setMethodCallHandler(_handleCall);
    try {
      await _channel.invokeMethod<void>('ready');
    } catch (_) {
      // Windows / 测试环境没有原生实现：静默降级。
    }
  }

  Future<dynamic> _handleCall(MethodCall call) async {
    if (call.method != 'open') return null;
    final link = IncomingLink.fromMap(call.arguments);
    if (link != null) _emit(link);
    return null;
  }

  void _emit(IncomingLink link) {
    if (_controller.hasListener) {
      _controller.add(link);
    } else {
      _pending.add(link);
    }
  }

  void _flushPending() {
    if (_pending.isEmpty) return;
    final queued = List<IncomingLink>.from(_pending);
    _pending.clear();
    for (final link in queued) {
      _controller.add(link);
    }
  }

  Future<void> dispose() async {
    _channel.setMethodCallHandler(null);
    await _controller.close();
  }
}
