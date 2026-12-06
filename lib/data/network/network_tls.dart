/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:io';

/// 全局 TLS 策略。
///
/// 默认严格校验证书；隐藏调试菜单开启「忽略 SSL 证书」后，所有通过
/// `dart:io` 发出的 HTTPS 请求（API、上传、预览图、HLS）都会接受自签名证书。
/// 开关是运行期可变的：回调每次握手时读取，切换后无需重启。
///
/// Gopeed 下载内核由原生 Go 实现，不经过这里的 HttpClient。
class NetworkTls {
  NetworkTls._();

  static bool allowBadCertificates = false;
}

/// 安装全局 HttpClient 覆盖，让 `HttpClient()` 创建出来的实例都读取 [NetworkTls]。
///
/// `badCertificateCallback` 始终安装（而不是只在开关打开时安装），这样在
/// 已经创建过 HttpClient / Dio 的情况下，用户切换开关也能立即生效。
class YunxHttpOverrides extends HttpOverrides {
  YunxHttpOverrides();

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.badCertificateCallback = (certificate, host, port) =>
        NetworkTls.allowBadCertificates;
    return client;
  }
}

void installNetworkTlsOverrides() {
  if (HttpOverrides.current is! YunxHttpOverrides) {
    HttpOverrides.global = YunxHttpOverrides();
  }
}
