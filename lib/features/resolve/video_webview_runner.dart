/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../data/log/app_log.dart';
import '../../data/network/video/video_webview.dart';

/// 基于 `webview_flutter` 的隐藏 WebView 取数实现。
///
/// 页面负责把 [WebViewWidget] 以 1×1、近乎透明的方式挂在结果页底层；这里只控制
/// WebViewController。抖音的页面挑战、详情 XHR 都依赖真实 WebView 渲染，纯 HTTP 拿不到。
class FlutterVideoWebViewRunner implements VideoWebViewRunner {
  FlutterVideoWebViewRunner({required this.controller}) {
    unawaited(_configure());
  }

  final WebViewController controller;
  bool _busy = false;

  Future<void> _configure() async {
    try {
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setBackgroundColor(const Color(0xFFFFFFFF));
      await controller.enableZoom(false);
    } catch (_) {
      // 配置失败会在 loadAndExtract 的首次 JS 调用中体现，不在这里打断页面。
    }
  }

  @override
  Future<String?> loadAndExtract({
    required String url,
    required String userAgent,
    required String readyCheckJs,
    required String extractJs,
    required Duration timeout,
    List<String> extraDocumentStartJs = const [],
  }) async {
    if (_busy) return null;
    _busy = true;
    try {
      await controller.setUserAgent(userAgent);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (pageUrl) {
            unawaited(_injectDocumentScripts(extraDocumentStartJs));
          },
          onPageFinished: (_) {
            unawaited(_injectDocumentScripts(extraDocumentStartJs));
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != false) {
              AppLog.instance.warning('抖音 WebView 页面加载错误：${error.description}');
            }
          },
        ),
      );
      await controller.loadRequest(Uri.parse(url));

      final deadline = DateTime.now().add(timeout);
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        final ready = await _evaluate(readyCheckJs);
        if (ready == 'true') {
          final raw = await _evaluate(extractJs);
          final text = _decodeJsString(raw);
          if (text.isNotEmpty) return text;
        }
      }
      AppLog.instance.warning('抖音 WebView 解析超时（${timeout.inSeconds}s）');
      return null;
    } catch (error) {
      AppLog.instance.warning('抖音 WebView 解析异常：$error');
      return null;
    } finally {
      _busy = false;
    }
  }

  Future<void> _injectDocumentScripts(List<String> scripts) async {
    if (scripts.isEmpty) return;
    for (final script in scripts) {
      try {
        await controller.runJavaScript(script);
      } catch (_) {
        // 页面尚未创建文档时注入会失败；onPageFinished 还会再补一次。
      }
    }
  }

  Future<String?> _evaluate(String script) async {
    try {
      final raw = await controller
          .runJavaScriptReturningResult(script)
          .timeout(const Duration(seconds: 3));
      return _decodeJsString(raw);
    } catch (_) {
      return null;
    }
  }

  /// `evaluateJavascript` 返回的是 JSON 编码后的 JS 值；字符串通常再套一层引号。
  String _decodeJsString(Object? raw) {
    if (raw == null) return '';
    var text = raw.toString();
    if (text == 'null') return '';
    for (var attempt = 0; attempt < 2; attempt++) {
      if (!(text.startsWith('"') && text.endsWith('"'))) break;
      try {
        final decoded = jsonDecode(text);
        if (decoded is! String) break;
        text = decoded;
      } catch (_) {
        break;
      }
    }
    return text;
  }
}

/// 测试与静态检查用：当前运行环境是否能创建 Android WebView。
bool get videoWebViewAvailable {
  try {
    return Platform.isAndroid;
  } catch (_) {
    return false;
  }
}
