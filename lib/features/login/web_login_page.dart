/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'login_spec.dart';

/// 登录结果。
class LoginResult {
  const LoginResult({required this.credential, required this.nickname});

  final Map<String, String> credential;
  final String nickname;
}

/// 通用网页登录页。
///
/// 用户在网页里完成登录后，这里轮询采样本站凭证：形态完整且与上次不同 → 网络校验，
/// 通过即返回；页面登录过程中会短暂出现半截 Cookie，靠形态预检挡掉。
class WebLoginPage extends StatefulWidget {
  const WebLoginPage({super.key, required this.spec});

  final LoginSpec spec;

  @override
  State<WebLoginPage> createState() => _WebLoginPageState();
}

class _WebLoginPageState extends State<WebLoginPage> {
  static const _pollInterval = Duration(milliseconds: 1500);
  static const _validateThrottle = Duration(seconds: 5);

  late final WebViewController _controller;
  Timer? _timer;

  static const _cookieChannel = MethodChannel('yunx/webview_cookie');

  String? _pendingCredential;
  String? _lastValidated;
  DateTime? _lastValidateAt;

  bool _busy = false;
  String _status = '请在网页中完成登录';

  /// 页面加载进度 0..1；1 = 加载完成
  double _progress = 0;
  String? _loadError;

  LoginSpec get spec => widget.spec;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFFFFFF))
      ..setUserAgent(spec.userAgent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (value) {
            if (!mounted) return;
            setState(() {
              _progress = value / 100;
              if (_progress > 0) _loadError = null;
            });
          },
          onPageFinished: (_) => _applyZoomFix(),
          onWebResourceError: (error) {
            // 只有主文档失败才整页报错，子资源失败忽略
            if (error.isForMainFrame == false) return;
            if (!mounted) return;
            setState(() => _loadError = error.description);
          },
        ),
      )
      ..loadRequest(Uri.parse(spec.loginUrl))
      ..enableZoom(true);
    _timer = Timer.periodic(_pollInterval, (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// 打开双指缩放的兜底：
  /// webview_flutter 没有暴露 useWideViewPort / builtInZoomControls 等设置，
  /// 只能在页面侧把站点的 viewport 限制放宽（部分站点用 touch-action 拦截手势，仍可能无效）。
  Future<void> _applyZoomFix() async {
    try {
      await _controller.runJavaScript(_zoomFixScript);
    } catch (_) {
      // 注入失败不影响登录流程
    }
  }

  static const _zoomFixScript = '''
(function () {
  try {
    var m = document.querySelector('meta[name=viewport]');
    if (!m) {
      m = document.createElement('meta');
      m.setAttribute('name', 'viewport');
      document.head.appendChild(m);
    }
    m.setAttribute('content', 'width=device-width, initial-scale=1, maximum-scale=5, user-scalable=yes');
    var style = document.createElement('style');
    style.textContent = 'html, body { touch-action: auto !important; }';
    document.head.appendChild(style);
  } catch (e) {}
})();
''';

  Future<Map<String, String>?> _sample() async {
    if (spec.source == CredentialSource.cookie) {
      // 官方 webview 包读不到 HttpOnly Cookie，走原生 CookieManager
      final cookie = await _cookieChannel.invokeMethod<String>(
        'getCookie',
        {'url': spec.loginUrl},
      );
      if (cookie == null || cookie.isEmpty) return null;
      return {'cookie': cookie};
    }

    final script = spec.sampleScript;
    if (script != null) {
      final raw = await _controller.runJavaScriptReturningResult(script);
      final decoded = _decodeJsValue(raw);
      if (decoded.isEmpty) return null;
      final parsed = spec.parseSample?.call(decoded) ?? const <String, String>{};
      return parsed.isEmpty ? null : parsed;
    }

    final key = spec.storageKey ?? '';
    final source = key.endsWith('_')
        ? "(function(){for(var i=0;i<localStorage.length;i++){"
            "var k=localStorage.key(i);if(k&&k.indexOf('$key')===0)"
            "return encodeURIComponent(localStorage.getItem(k));}return '';})()"
        : "encodeURIComponent(localStorage.getItem('$key')||'')";
    final raw = await _controller.runJavaScriptReturningResult(source);
    final decoded = _decodeJsValue(raw);
    if (decoded.isEmpty) return null;
    return {'accessToken': decoded};
  }

  String _decodeJsValue(Object? raw) {
    final text = raw?.toString().trim() ?? '';
    if (text.isEmpty || text == '""' || text == 'null') return '';
    final unquoted =
        text.length >= 2 && text.startsWith('"') && text.endsWith('"')
            ? text.substring(1, text.length - 1)
            : text;
    try {
      return Uri.decodeComponent(unquoted);
    } catch (_) {
      return unquoted;
    }
  }

  Future<void> _poll() async {
    if (_busy) return;
    try {
      final credential = await _sample();
      if (credential == null || !spec.isPlausible(credential)) return;
      final signature = jsonEncode(credential);
      if (signature == _lastValidated) return;

      final now = DateTime.now();
      final last = _lastValidateAt;
      if (last != null && now.difference(last) < _validateThrottle) return;

      _pendingCredential = signature;
      await _validateAndSave(credential);
    } catch (_) {
      // 采样失败按"还没登录好"处理，继续轮询
    }
  }

  Future<void> _validateAndSave(Map<String, String> credential) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = '正在校验登录状态…';
    });

    final validate = spec.validate;
    final nickname = validate == null ? '已登录' : await validate(credential);
    if (!mounted) return;

    _lastValidated = _pendingCredential;
    _lastValidateAt = DateTime.now();

    if (nickname == null) {
      setState(() {
        _busy = false;
        _status = '还没检测到完整登录状态';
      });
      return;
    }

    setState(() {
      _busy = false;
      _status = '登录成功';
    });
    Navigator.of(context).pop(
      LoginResult(credential: credential, nickname: nickname),
    );
  }

  Future<void> _manualSave() async {
    final credential = await _sample();
    if (credential == null || !spec.isPlausible(credential)) {
      if (!mounted) return;
      setState(() => _status = '仍未读到登录凭证，请确认已在网页登录完成');
      return;
    }
    await _validateAndSave(credential);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('${spec.displayName}登录'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _manualSave,
            child: const Text('保存'),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: theme.colorScheme.surfaceContainerHigh,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_status, style: theme.textTheme.bodySmall),
                ),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          // 页面加载进度：不显示进度就等于白屏，用户会以为卡死
          if (_progress < 1 && _loadError == null)
            LinearProgressIndicator(value: _progress, minHeight: 2),
          Expanded(
            child: Stack(
              children: [
                WebViewWidget(controller: _controller),
                if (_loadError != null)
                  _LoadErrorView(
                    message: _loadError!,
                    onRetry: () {
                      setState(() {
                        _loadError = null;
                        _progress = 0;
                      });
                      _controller.reload();
                    },
                  )
                else if (_progress <= 0.05)
                  const ColoredBox(
                    color: Color(0xFFFFFFFF),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 16),
                          Text('正在加载登录页…'),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadErrorView extends StatelessWidget {
  const _LoadErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off, size: 48, color: theme.colorScheme.error),
              const SizedBox(height: 12),
              Text('登录页加载失败', style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('重试')),
            ],
          ),
        ),
      ),
    );
  }
}
