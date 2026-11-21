/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:dio/dio.dart';

import 'announcement_models.dart';

class AnnouncementException implements Exception {
  const AnnouncementException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 应用内公告接口。
///
/// 服务端目前是 HTTP 明文，Android 侧由 network_security_config.xml 只放行
/// `yunx.cyqawa.os.kg`，不要改成全应用允许明文。
class AnnouncementApi {
  AnnouncementApi({Dio? dio})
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
  static const int pageSize = 100;

  final Dio _dio;

  Future<AnnouncementPage> fetchPage({
    int page = 1,
    int pageSize = pageSize,
  }) async {
    final raw = await _get(
      '/api/v1/announcements',
      queryParameters: {'page': page, 'pageSize': pageSize},
    );
    try {
      return AnnouncementPage.fromJson(raw as Map);
    } catch (_) {
      throw const AnnouncementException('数据解析失败');
    }
  }

  Future<Announcement> fetchDetail(String id) async {
    final raw = await _get('/api/v1/announcements/${Uri.encodeComponent(id)}');
    try {
      final map = raw as Map;
      return Announcement.fromJson(map);
    } catch (_) {
      throw const AnnouncementException('数据解析失败');
    }
  }

  Future<dynamic> _get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
      );
    } on DioException catch (error) {
      final attached = error.response;
      if (attached == null) {
        final message = error.message?.trim();
        throw AnnouncementException(
          message == null || message.isEmpty
              ? 'DioException'
              : 'DioException: $message',
        );
      }
      response = attached;
    }

    final status = response.statusCode ?? 0;
    final body = response.data;
    final text = body is String ? body.trim() : '';
    if (text.isEmpty && (body == null || body is String)) {
      throw AnnouncementException('响应为空（HTTP $status）');
    }

    dynamic decoded;
    try {
      decoded = body is String ? jsonDecode(body) : body;
    } catch (_) {
      throw const AnnouncementException('响应格式异常');
    }
    if (decoded is! Map) throw const AnnouncementException('响应格式异常');

    if (decoded['success'] != true) {
      final message = decoded['message'];
      throw AnnouncementException(
        message is String && message.trim().isNotEmpty
            ? message.trim()
            : '请求失败',
      );
    }
    if (!decoded.containsKey('data') || decoded['data'] == null) {
      throw const AnnouncementException('响应数据为空');
    }
    return decoded['data'];
  }
}
