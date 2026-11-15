/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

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

  InAppWebViewController? _controller;
  Timer? _timer;

  String? _pendingCredential;
  String? _lastValidated;
  DateTime? _lastValidateAt;

  bool _busy = false;
  String _status = '请在网页中完成登录';

  LoginSpec get spec => widget.spec;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_pollInterval, (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<Map<String, String>?> _sample() async {
    if (spec.source == CredentialSource.cookie) {
      final cookies = await CookieManager.instance().getCookies(
        url: WebUri(spec.loginUrl),
      );
      if (cookies.isEmpty) return null;
      return {
        'cookie': cookies.map((c) => '${c.name}=${c.value}').join('; '),
      };
    }

    final controller = _controller;
    if (controller == null) return null;
    final key = spec.storageKey ?? '';
    final source = key.endsWith('_')
        ? "(function(){for(var i=0;i<localStorage.length;i++){"
            "var k=localStorage.key(i);if(k&&k.indexOf('$key')===0)"
            "return encodeURIComponent(localStorage.getItem(k));}return '';})()"
        : "encodeURIComponent(localStorage.getItem('$key')||'')";
    final raw = await controller.evaluateJavascript(source: source);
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
          Expanded(
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(spec.loginUrl)),
              initialSettings: InAppWebViewSettings(
                userAgent: spec.userAgent,
                javaScriptEnabled: true,
                domStorageEnabled: true,
                thirdPartyCookiesEnabled: true,
                sharedCookiesEnabled: true,
              ),
              onWebViewCreated: (controller) => _controller = controller,
            ),
          ),
        ],
      ),
    );
  }
}
