/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:dio/dio.dart';

import 'network_logging.dart';
import 'quark_constants.dart';

/// 业务接口用的 Dio 实例。
///
/// 超时与 Android 版一致（连接 15s / 读取 60s）；状态码一律放行，
/// 由各 API 自己按响应体判断，便于把服务端的 message 透给用户。
/// 失败请求统一由 [DriveNetworkLogInterceptor] 写脱敏日志。
Dio createApiDio() {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 60),
      sendTimeout: const Duration(seconds: 30),
      headers: {'User-Agent': QuarkConstants.apiUserAgent},
      responseType: ResponseType.json,
      validateStatus: (_) => true,
    ),
  );
  dio.interceptors.add(const DriveNetworkLogInterceptor());
  return dio;
}
