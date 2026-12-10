/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart' as win;

import '../../core/platform.dart';

typedef LoginProgressCallback = void Function(double? progress);
typedef LoginErrorCallback = void Function(String message);

/// 登录 WebView 初始化失败。Windows 上 [runtimeMissing] 表示缺 WebView2 Runtime。
class LoginWebViewUnavailable implements Exception {
  const LoginWebViewUnavailable(this.message, {this.runtimeMissing = false});

  final String message;
  final bool runtimeMissing;

  @override
  String toString() => message;
}

/// 网页已经打开但加载失败。
class LoginWebViewException implements Exception {
  const LoginWebViewException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 登录页依赖的最小 WebView 能力。
///
/// Android/iOS 用官方 `webview_flutter`，Windows 用 WebView2 插件；登录采样、
/// 教程、手动粘贴等业务逻辑仍留在 [WebLoginPage]，不随平台复制。
abstract interface class LoginWebViewAdapter {
  set onProgress(LoginProgressCallback? value);
  set onError(LoginErrorCallback? value);
  set onPageFinished(VoidCallback? value);

  Future<void> initialize();
  Future<void> setUserAgent(String userAgent);

  /// 清会话、加载登录页，并在必要时清 localStorage 后再刷新一次。
  Future<void> prepareLogin(Uri url);

  Future<void> reload();
  Future<void> runJavaScript(String script);
  Future<Object?> runJavaScriptResult(String script);

  /// 返回可直接作为 Cookie 请求头的文本；没有 Cookie 时返回空串。
  Future<String> readCookieHeader(String url);

  Widget build(BuildContext context);
  Future<void> dispose();
}

/// 按平台选择适配器。测试可直接构造 [WebLoginPage] 注入 fake。
LoginWebViewAdapter createLoginWebViewAdapter() {
  if (AppPlatform.isWindows) return WindowsLoginWebViewAdapter();
  return FlutterLoginWebViewAdapter();
}

/// Android / iOS：官方 webview_flutter。
class FlutterLoginWebViewAdapter implements LoginWebViewAdapter {
  FlutterLoginWebViewAdapter();

  static const _cookieChannel = MethodChannel('yunx/webview_cookie');

  final WebViewController _controller = WebViewController();
  LoginProgressCallback? _onProgress;
  LoginErrorCallback? _onError;
  VoidCallback? _onPageFinished;
  bool _initialized = false;

  @override
  set onProgress(LoginProgressCallback? value) => _onProgress = value;

  @override
  set onError(LoginErrorCallback? value) => _onError = value;

  @override
  set onPageFinished(VoidCallback? value) => _onPageFinished = value;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _controller.setBackgroundColor(const Color(0xFFFFFFFF));
    await _controller.setNavigationDelegate(
      NavigationDelegate(
        onProgress: (value) => _onProgress?.call(value / 100),
        onPageFinished: (_) => _onPageFinished?.call(),
        onWebResourceError: (error) {
          if (error.isForMainFrame == false) return;
          _onError?.call(error.description);
        },
      ),
    );
    await _controller.enableZoom(true);
    _initialized = true;
  }

  @override
  Future<void> setUserAgent(String userAgent) =>
      _controller.setUserAgent(userAgent);

  @override
  Future<void> prepareLogin(Uri url) async {
    try {
      await _cookieChannel.invokeMethod<void>('clearCookies');
    } catch (_) {
      // 没有原生 CookieManager 时继续尝试 WebView 自身清理。
    }
    try {
      await _controller.clearLocalStorage();
    } catch (_) {}
    try {
      await _controller.clearCache();
    } catch (_) {}
    await _controller.loadRequest(url);
  }

  @override
  Future<void> reload() => _controller.reload();

  @override
  Future<void> runJavaScript(String script) =>
      _controller.runJavaScript(script);

  @override
  Future<Object?> runJavaScriptResult(String script) =>
      _controller.runJavaScriptReturningResult(script);

  @override
  Future<String> readCookieHeader(String url) async {
    try {
      final cookie = await _cookieChannel.invokeMethod<String>('getCookie', {
        'url': url,
      });
      return cookie ?? '';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);

  @override
  Future<void> dispose() async {}
}

/// Windows：Edge WebView2。使用独立插件，但向登录页暴露同一套适配接口。
class WindowsLoginWebViewAdapter implements LoginWebViewAdapter {
  WindowsLoginWebViewAdapter();

  final win.WebviewController _controller = win.WebviewController();
  LoginProgressCallback? _onProgress;
  LoginErrorCallback? _onError;
  VoidCallback? _onPageFinished;
  StreamSubscription<win.LoadingState>? _loadingSubscription;
  StreamSubscription<win.WebErrorStatus>? _errorSubscription;
  Completer<bool>? _navigation;
  bool _initialized = false;

  @override
  set onProgress(LoginProgressCallback? value) => _onProgress = value;

  @override
  set onError(LoginErrorCallback? value) => _onError = value;

  @override
  set onPageFinished(VoidCallback? value) => _onPageFinished = value;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    String? version;
    try {
      version = await win.WebviewController.getWebViewVersion();
    } catch (error) {
      throw LoginWebViewUnavailable(
        'WebView2 初始化失败：$error',
        runtimeMissing: true,
      );
    }
    if (version == null || version.trim().isEmpty) {
      throw const LoginWebViewUnavailable(
        '未检测到 Microsoft Edge WebView2 运行时',
        runtimeMissing: true,
      );
    }
    try {
      await _controller.initialize();
      await _controller.setBackgroundColor(const Color(0xFFFFFFFF));
      await _controller.setPopupWindowPolicy(
        win.WebviewPopupWindowPolicy.sameWindow,
      );
      await _controller.setZoomControlEnabled(true);
      await _controller.setDevToolsEnabled(false);
      _loadingSubscription = _controller.loadingState.listen((state) {
        if (state == win.LoadingState.loading) {
          _onProgress?.call(null);
        } else if (state == win.LoadingState.navigationCompleted) {
          _onProgress?.call(1);
          _onPageFinished?.call();
          _completeNavigation(true);
        }
      });
      _errorSubscription = _controller.onLoadError.listen((status) {
        _onError?.call('网页加载失败（${status.name}）');
        _completeNavigation(false);
      });
      _initialized = true;
    } on LoginWebViewUnavailable {
      rethrow;
    } catch (error) {
      throw LoginWebViewUnavailable('WebView2 初始化失败：$error');
    }
  }

  @override
  Future<void> setUserAgent(String userAgent) =>
      _controller.setUserAgent(userAgent);

  @override
  Future<void> prepareLogin(Uri url) async {
    await _controller.clearCookies();
    await _controller.clearCache();
    final first = _beginNavigation();
    await _controller.loadUrl(url.toString());
    final loaded = await first.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () => false,
    );
    if (!loaded) throw const LoginWebViewException('网页加载失败');

    // WebView2 的资料目录会保留 localStorage；仅清 Cookie 不足以切换账号。
    // 首次页面加载完成后清一次，再刷新回登录页。
    try {
      await _controller.executeScript(
        'try { localStorage.clear(); sessionStorage.clear(); } catch (e) {}',
      );
    } catch (_) {}
    final second = _beginNavigation();
    await _controller.reload();
    final reloaded = await second.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () => false,
    );
    if (!reloaded) throw const LoginWebViewException('网页加载失败');
  }

  @override
  Future<void> reload() => _controller.reload();

  @override
  Future<void> runJavaScript(String script) =>
      _controller.executeScript(script);

  @override
  Future<Object?> runJavaScriptResult(String script) =>
      _controller.executeScript(script);

  @override
  Future<String> readCookieHeader(String url) async {
    final cookies = await _controller.getCookies(url);
    final now = DateTime.now();
    final values = <String, String>{};
    for (final cookie in cookies) {
      if (cookie.expires != null && !cookie.expires!.isAfter(now)) continue;
      values[cookie.name] = cookie.value;
    }
    return values.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join('; ');
  }

  Completer<bool> _beginNavigation() {
    final completer = Completer<bool>();
    _navigation = completer;
    return completer;
  }

  void _completeNavigation(bool success) {
    final completer = _navigation;
    _navigation = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete(success);
    }
  }

  @override
  Widget build(BuildContext context) => win.Webview(_controller);

  @override
  Future<void> dispose() async {
    await _loadingSubscription?.cancel();
    await _errorSubscription?.cancel();
    await _controller.dispose();
  }
}
