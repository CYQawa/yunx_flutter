/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../data/network/xunlei_api.dart';

/// 迅雷验证页的应用内承载（对齐 Android 版 `XunleiVerifyWebViewScreen`）。
///
/// 两个必须点（反编译 vertifyPhone.js 得出）：
/// 1. `XlCaptcha.init` 必须带非空 `IFRAME_BOX_ID`，否则 `modifyConfig` 调用包里不存在的
///    `isMobileSDK()` 抛错 → init 中止 → 面板永久空白；
/// 2. 页面用 `parseQueryString(location.href)` 读 `deviceid`，必须把 deviceid 拼进 URL，
///    否则点「获取验证码」报 deviceid 不能为空。
///
/// 验证成功通过 JS 桥回传，返回 true；用户返回 / 跳外域返回 false。
class XunleiVerifyPage extends StatefulWidget {
  const XunleiVerifyPage({
    super.key,
    required this.verifyUrl,
    required this.deviceId,
  });

  final String verifyUrl;

  /// 设备签名 `div101.xxx`（与 v3/login 的 devicesign 一致，否则报「登录信息已过期」）
  final String deviceId;

  @override
  State<XunleiVerifyPage> createState() => _XunleiVerifyPageState();
}

class _XunleiVerifyPageState extends State<XunleiVerifyPage> {
  late final WebViewController _controller;
  bool _finished = false;
  double _progress = 0;

  bool get _trustedInitialUrl => _isTrustedPage(widget.verifyUrl);

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFFFFFF))
      ..setUserAgent(XunleiApi.appUa)
      ..enableZoom(true)
      ..addJavaScriptChannel(
        'XLJSWebViewBridge',
        onMessageReceived: (message) {
          if (_finished) return;
          _finished = true;
          if (mounted) Navigator.of(context).pop(true);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (value) {
            if (!mounted) return;
            setState(() => _progress = value / 100);
          },
          onPageStarted: (url) {
            if (!_isTrustedPage(url)) {
              _finish(false);
            }
          },
          onPageFinished: (url) {
            if (!_isTrustedPage(url)) return;
            _controller.runJavaScript(_buildInitScript(widget.deviceId));
          },
          onNavigationRequest: (request) {
            if (_isTrustedCallback(request.url)) {
              _finish(true);
              return NavigationDecision.prevent;
            }
            if (!_isTrustedPage(request.url)) {
              _finish(false);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );

    // 【修复点】页面只认 URL 里的 deviceid，必须拼进 URL
    _controller.loadRequest(
      Uri.parse(
        _trustedInitialUrl ? _withDeviceId(widget.verifyUrl, widget.deviceId) : 'about:blank',
      ),
    );
    if (!_trustedInitialUrl) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish(false));
    }
  }

  void _finish(bool success) {
    if (_finished) return;
    _finished = true;
    if (mounted) Navigator.of(context).pop(success);
  }

  static bool _isTrustedPage(String? url) {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return uri.scheme.toLowerCase() == 'https' &&
        (host == 'xunlei.com' || host.endsWith('.xunlei.com'));
  }

  static bool _isTrustedCallback(String? url) {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null) return false;
    return uri.scheme.toLowerCase() == 'xlaccsdk01' &&
        uri.host.toLowerCase() == 'xunlei.com' &&
        uri.path == '/callback';
  }

  /// 把 deviceid 安全地拼到 reviewurl 后面（页面只认 URL 里的 deviceid）
  static String _withDeviceId(String url, String deviceId) {
    if (deviceId.isEmpty) return url;
    final separator = url.contains('?') ? '&' : '?';
    return '$url${separator}deviceid=${Uri.encodeComponent(deviceId)}';
  }

  /// 核心修复脚本：设置 window.env / 注入 isMobileSDK 桩 / 带 IFRAME_BOX_ID 调 init /
  /// VERTIFYSUCCFUNC 通过 JS 桥回传成功结果。
  static String _buildInitScript(String deviceId) {
    final pkg = _jsQuote('ANDROID-com.xunlei.downloadprovider');
    final clientVersion = _jsQuote(XunleiApi.appClientVersion);
    final deviceIdJs = _jsQuote(deviceId);
    return '''
(function(){
  try {
    window.env = 'android';
    window.appid = '40';
    window.appName = $pkg;
    window.clientVersion = $clientVersion;
    window.deviceid = $deviceIdJs;
    window.platformVersion = '10';
    window.event = 'login3';
  } catch(e) {}
  // webview_flutter 的 JS 通道只提供 postMessage；补一个 onVerifyResult 别名，
  // 使页面里的 VERTIFYSUCCFUNC 与原版保持同样的调用形态。
  try {
    var __bridge = window.XLJSWebViewBridge;
    if (__bridge && !__bridge.onVerifyResult) {
      __bridge.onVerifyResult = function(s){ __bridge.postMessage(s); };
    }
  } catch(e) {}
  function fire(){
    if (window.__xunleiInited) return true;
    if (window.XlCaptcha && typeof window.XlCaptcha.init === 'function') {
      try {
        if (typeof window.XlCaptcha.isMobileSDK !== 'function') {
          window.XlCaptcha.isMobileSDK = function(){ return false; };
        }
        window.XlCaptcha.init({
          appid: '40',
          appName: $pkg,
          clientVersion: $clientVersion,
          deviceid: $deviceIdJs,
          event: 'login3',
          platformVersion: '10',
          IFRAME_BOX_ID: 'captch-wrap',
          VERTIFYSUCCFUNC: function(res){
            try { window.XLJSWebViewBridge.onVerifyResult(JSON.stringify(res || {})); } catch(e){}
          }
        });
        window.__xunleiInited = true;
        return true;
      } catch(e) { console.error('XlCaptcha.init failed', e); }
    }
    return false;
  }
  if (!fire()) {
    var t = setInterval(function(){ if (fire()) { clearInterval(t); } }, 120);
    setTimeout(function(){ clearInterval(t); }, 10000);
  }
})();
''';
  }

  static String _jsQuote(String value) =>
      '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('迅雷安全验证')),
      body: Column(
        children: [
          if (_progress < 1) LinearProgressIndicator(value: _progress, minHeight: 2),
          Expanded(child: WebViewWidget(controller: _controller)),
        ],
      ),
    );
  }
}
