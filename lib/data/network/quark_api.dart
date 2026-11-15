/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:dio/dio.dart';

import 'http_client.dart';
import 'quark_constants.dart';
import 'quark_models.dart';

/// 夸克网盘接口（对齐 Android 版 QuarkApi.kt 的分享相关部分）。
///
/// 当前只实现「免登录」链路：取分享凭证 → 列文件 → 游客取直链。
/// 游客态有约 50MB 的大小限制，超出会返回 [QuarkConstants.codeGuestSizeLimit]。
class QuarkApi {
  QuarkApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;

  /// 游客态令牌（`__pugs=...`），由取链响应下发，下载直链时必须带上。
  String _guestCookie = '';

  String get guestCookie => _guestCookie;

  /// 1) 取分享凭证
  Future<ShareSession> getShareToken(String shareId, String? pwd) async {
    final data = await _postJson(
      QuarkConstants.shareTokenUrl,
      {
        'pwd_id': shareId,
        'passcode': pwd ?? '',
        'support_visit_limit_private_share': true,
      },
      withGuestCookie: true,
    );
    final session = ShareSession(
      stoken: data['stoken'] as String? ?? '',
      title: data['title'] as String? ?? '',
      firstFid: data['first_fid'] as String? ?? '',
    );
    if (session.stoken.isEmpty) {
      throw const QuarkApiException('分享凭证为空，分享可能已失效');
    }
    return session;
  }

  /// 2) 列分享文件
  Future<List<ShareFile>> getShareFiles({
    required String shareId,
    required String stoken,
    String pdirFid = QuarkConstants.defaultPdirFid,
    int page = 1,
    int size = 100,
  }) async {
    final base = Uri.parse(QuarkConstants.shareDetailUrl);
    final uri = base.replace(
      queryParameters: {
        ...base.queryParameters,
        'pwd_id': shareId,
        'stoken': stoken,
        'pdir_fid': pdirFid,
        'ver': '2',
        'force': '0',
        '_page': '$page',
        '_size': '$size',
        '_fetch_banner': '0',
        '_fetch_share': '0',
        'fetch_relate_conversation': '0',
        '_fetch_total': '1',
        '_sort': 'file_type:asc,file_name:asc',
      },
    );

    final response = await _dio.getUri(
      uri,
      options: Options(
        headers: {
          // 该接口不带 Origin / Referer 会返回 400
          'Origin': 'https://pan.quark.cn',
          'Referer': 'https://pan.quark.cn/',
          if (_guestCookie.isNotEmpty) 'Cookie': _guestCookie,
        },
      ),
    );

    final json = _decode(response);
    _mergeGuestCookie(response);
    final data = _unwrap(json);

    final list = data['list'];
    if (list is! List) return const [];
    return [
      for (final item in list)
        if (item is Map<String, dynamic>) ShareFile.fromJson(item),
    ];
  }

  /// 3) 游客免转存取直链
  Future<DownloadLink> getDownloadLink({
    required String fid,
    required String fidToken,
    required String shareId,
    required String stoken,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(QuarkConstants.downloadUrl),
      data: {
        'fids': [fid],
        'fids_token': [fidToken],
        'pwd_id': shareId,
        'stoken': stoken,
        'speedup_session': '',
        'token': '',
      },
      options: Options(
        headers: {
          'Content-Type': 'application/json',
          if (_guestCookie.isNotEmpty) 'Cookie': _guestCookie,
        },
      ),
    );

    // 先取本次响应的 __pugs：直链签名与本次响应绑定，不能沿用上一次的值
    final responseCookie = _pugsFromSetCookies(response);
    if (responseCookie != null) _guestCookie = responseCookie;

    final json = _decode(response);
    final code = (json['code'] as num?)?.toInt() ?? 0;
    final status = (json['status'] as num?)?.toInt() ?? 0;
    if (status != 200 && code != 0) {
      throw QuarkApiException(_guestErrorMessage(json), code);
    }

    final data = json['data'];
    if (data is! List || data.isEmpty) {
      throw const QuarkApiException('未取到下载直链');
    }
    final item = data.first;
    if (item is! Map<String, dynamic>) {
      throw const QuarkApiException('未取到下载直链');
    }

    final url = item['download_url'] as String? ?? '';
    if (url.isEmpty) {
      throw const QuarkApiException('未取到下载直链');
    }

    return DownloadLink(
      fid: item['fid'] as String? ?? fid,
      fileName: (item['file_name'] ?? item['filename'] ?? '') as String,
      url: url,
      size: (item['size'] as num?)?.toInt() ?? 0,
      cookie: responseCookie ?? _guestCookie,
    );
  }

  void dispose() => _dio.close(force: true);

  // ---------- 内部 ----------

  Future<Map<String, dynamic>> _postJson(
    String url,
    Map<String, dynamic> body, {
    bool withGuestCookie = false,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(url),
      data: body,
      options: Options(
        headers: {
          'Content-Type': 'application/json',
          if (withGuestCookie && _guestCookie.isNotEmpty) 'Cookie': _guestCookie,
        },
      ),
    );
    final json = _decode(response);
    _mergeGuestCookie(response);
    return _unwrap(json);
  }

  /// 解析响应体；非 JSON（风控页 / HTML 错误页）时带上状态码
  Map<String, dynamic> _decode(Response<dynamic> response) {
    final raw = response.data;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is String) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
      } on FormatException {
        // 落到下面统一报错
      }
    }
    throw QuarkApiException('响应解析失败（HTTP ${response.statusCode}）');
  }

  /// 校验信封并取出 data
  Map<String, dynamic> _unwrap(Map<String, dynamic> json) {
    final status = (json['status'] as num?)?.toInt() ?? 0;
    if (status != 200) {
      final message = (json['message'] as String?)?.trim() ?? '';
      throw QuarkApiException(
        message.isEmpty ? '请求失败（$status）' : message,
        (json['code'] as num?)?.toInt(),
      );
    }
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const QuarkApiException('响应缺少数据');
    }
    return data;
  }

  String _guestErrorMessage(Map<String, dynamic> json) {
    final code = (json['code'] as num?)?.toInt();
    final message = (json['message'] as String?)?.trim() ?? '';
    return switch (code) {
      QuarkConstants.codeGuestSizeLimit => '文件超出游客下载大小上限，登录后可下载更大的文件',
      QuarkConstants.codeLoginRequired => '该分享需要登录后才能下载',
      _ => message.isEmpty ? '获取下载直链失败' : message,
    };
  }

  /// 从 Set-Cookie 里取游客令牌，返回可直接当 Cookie 头用的 `__pugs=值`
  String? _pugsFromSetCookies(Response<dynamic> response) {
    final cookies = response.headers['set-cookie'] ?? const <String>[];
    for (final cookie in cookies) {
      final value = cookie.split(';').first.trim();
      if (value.startsWith('__pugs=') && value.length > '__pugs='.length) {
        return value;
      }
    }
    return null;
  }

  void _mergeGuestCookie(Response<dynamic> response) {
    final cookie = _pugsFromSetCookies(response);
    if (cookie != null) _guestCookie = cookie;
  }
}
