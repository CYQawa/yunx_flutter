/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:dio/dio.dart';

import 'developer_models.dart';

class DeveloperApiException implements Exception {
  const DeveloperApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 支持开发者列表接口。
///
/// 与公告服务共用同一个 HTTP 域名（目前仍是 HTTP，Android 侧只在
/// network_security_config.xml 放行该域），接口按
/// http://yunx.cyqawa.os.kg/API-Developers.md 实现。
class DeveloperApi {
  DeveloperApi({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl,
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 15),
              responseType: ResponseType.plain,
              validateStatus: (_) => true,
              headers: const {
                'Accept': 'application/json',
                'User-Agent': 'YunX',
              },
            ),
          );

  static const String baseUrl = 'http://yunx.cyqawa.os.kg';
  static const Duration cacheTtl = Duration(minutes: 10);

  static List<Developer>? _cached;
  static DateTime? _cachedAt;

  /// 测试或需要强制刷新时清空进程内缓存。
  static void clearCache() {
    _cached = null;
    _cachedAt = null;
  }

  final Dio _dio;

  Future<List<Developer>> fetchDevelopers({bool force = false}) async {
    if (!force) {
      final cached = _cached;
      final cachedAt = _cachedAt;
      if (cached != null &&
          cachedAt != null &&
          DateTime.now().difference(cachedAt) < cacheTtl) {
        return cached;
      }
    }

    final raw = await _get('/api/v1/developers');
    final data = raw is Map ? raw['data'] : null;
    if (data is! Map) {
      throw const DeveloperApiException('响应数据为空');
    }
    final rawList = data['list'];
    if (rawList is! List) {
      throw const DeveloperApiException('响应格式异常');
    }
    final result = <Developer>[];
    for (final item in rawList) {
      if (item is! Map) continue;
      final developer = Developer.fromJson(item);
      // id 用作列表 key，qrImage 是详情页的核心内容；缺一个都不展示。
      if (developer.id.isEmpty || developer.qrImage.isEmpty) continue;
      result.add(developer);
    }
    final snapshot = List<Developer>.unmodifiable(result);
    _cached = snapshot;
    _cachedAt = DateTime.now();
    return snapshot;
  }

  Future<dynamic> _get(String path) async {
    Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(path);
    } on DioException catch (error) {
      final attached = error.response;
      if (attached == null) {
        final message = error.message?.trim();
        throw DeveloperApiException(
          message == null || message.isEmpty ? '网络请求失败' : '网络请求失败：$message',
        );
      }
      response = attached;
    }

    final status = response.statusCode ?? 0;
    final body = response.data;
    final text = body is String ? body.trim() : '';
    if (text.isEmpty && (body == null || body is String)) {
      throw DeveloperApiException('响应为空（HTTP $status）');
    }

    dynamic decoded;
    try {
      decoded = body is String ? jsonDecode(body) : body;
    } catch (_) {
      throw const DeveloperApiException('响应格式异常');
    }
    if (decoded is! Map) throw const DeveloperApiException('响应格式异常');

    if (decoded['success'] != true) {
      final message = decoded['message'];
      throw DeveloperApiException(
        message is String && message.trim().isNotEmpty
            ? message.trim()
            : '请求失败',
      );
    }
    if (!decoded.containsKey('data') || decoded['data'] == null) {
      throw const DeveloperApiException('响应数据为空');
    }
    return decoded;
  }
}
