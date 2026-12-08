/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 隐藏 WebView 的取数接口（目前只有抖音需要）。
///
/// 数据层只声明能力，真正的 `webview_flutter` 控制器由页面注入，避免数据层依赖
/// Widget / PlatformView；测试时可传入 fake，或传 null 走纯 HTTP 回退。
abstract interface class VideoWebViewRunner {
  /// 打开页面、等待 [readyCheckJs] 返回 true，然后执行 [extractJs] 并返回结果文本。
  ///
  /// [extraDocumentStartJs] 会在每次文档开始时注入（抖音用它挂钩详情 XHR）。
  /// 超时或页面没有产出时返回 null，由解析器回退到 HTTP 路线。
  Future<String?> loadAndExtract({
    required String url,
    required String userAgent,
    required String readyCheckJs,
    required String extractJs,
    required Duration timeout,
    List<String> extraDocumentStartJs = const [],
  });
}
