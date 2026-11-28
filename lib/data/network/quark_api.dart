/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:dio/dio.dart';

import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'http_client.dart';
import 'quark_constants.dart';
import 'quark_models.dart';
import 'quark_upload.dart';
import 'session_cookie.dart';

/// 夸克网盘接口（对齐 Android 版 QuarkApi.kt）。
///
/// 分享链路同时支持游客与登录态；个人网盘链路使用账号 Cookie。
class QuarkApi {
  QuarkApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;

  /// 游客态令牌（`__pugs=...`），由取链响应下发，下载直链时必须带上。
  String _guestCookie = '';

  String get guestCookie => _guestCookie;

  // ---------- 分享解析 ----------

  /// 1) 取分享凭证。`cookie` 为空时走游客。
  Future<ShareSession> getShareToken(
    String shareId,
    String? pwd, {
    String cookie = '',
  }) async {
    final data = await _postJson(
      QuarkConstants.shareTokenUrl,
      {
        'pwd_id': shareId,
        'passcode': pwd ?? '',
        'support_visit_limit_private_share': true,
      },
      cookie: cookie,
      guest: cookie.isEmpty,
    );
    final session = ShareSession(
      shareId: shareId,
      stoken: '${data['stoken'] ?? ''}',
      title: '${data['title'] ?? ''}',
      firstFid: '${data['first_fid'] ?? ''}',
    );
    if (session.stoken.isEmpty) {
      throw const QuarkApiException('分享凭证为空，分享可能已失效');
    }
    return session;
  }

  /// 2) 列分享文件。
  Future<List<ShareFile>> getShareFiles({
    required String shareId,
    required String stoken,
    String pdirFid = QuarkConstants.defaultPdirFid,
    int page = 1,
    int size = 100,
    String cookie = '',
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
      options: Options(headers: _shareHeaders(cookie)),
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

  /// 3) 游客免转存取直链（约 50MB 以内可用）。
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
          'User-Agent': QuarkConstants.apiUserAgent,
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
    final link = _linkFromDownloadJson(json, fid);
    return DownloadLink(
      fid: link.fid,
      fileName: link.fileName,
      url: link.url,
      size: link.size,
      cookie: responseCookie ?? _guestCookie,
    );
  }

  /// 3b) 登录态免转存取直链（直接用分享凭证，不进用户网盘）。
  Future<DownloadLink> getShareDownloadLinkWithoutSave({
    required String fid,
    required String fidToken,
    required String shareId,
    required String stoken,
    required String cookie,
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
      options: Options(headers: _jsonHeaders(cookie)),
    );
    final json = _decode(response);
    final code = (json['code'] as num?)?.toInt() ?? 0;
    final status = (json['status'] as num?)?.toInt() ?? 0;
    if (status != 200 && code != 0) {
      final message = '${json['message'] ?? ''}'.trim();
      throw QuarkApiException(switch (code) {
        31001 => '夸克登录已过期，请重新登录',
        23018 => '服务端仍按游客大小限制，请转存后再下载',
        _ => message.isEmpty ? '获取下载直链失败' : message,
      }, code);
    }
    return _linkFromDownloadJson(json, fid);
  }

  // ---------- 个人网盘 ----------

  /// 云盘文件列表（自动翻页，封顶 100 页）。
  Future<List<ShareFile>> listCloudFiles({
    required String cookie,
    String pdirFid = QuarkConstants.defaultPdirFid,
    int page = 1,
    int size = 100,
  }) async {
    final all = <ShareFile>[];
    var current = page;
    while (true) {
      final uri = Uri.parse(
        '${QuarkConstants.cloudFileSortUrl}'
        '&uc_param_str=&pdir_fid=$pdirFid&_page=$current&_size=$size'
        '&_fetch_total=1&_fetch_sub_dirs=0'
        '&_sort=file_type:asc,updated_at:desc'
        '&fetch_all_file=1&fetch_risk_file_name=1',
      );
      final response = await _dio.getUri(
        uri,
        options: Options(headers: _shareHeaders(cookie)),
      );
      final data = _unwrap(_decode(response));
      final list = data['list'];
      final batch = <ShareFile>[
        if (list is List)
          for (final item in list)
            if (item is Map<String, dynamic>) _cloudFile(item, cookie),
      ];
      all.addAll(batch);
      if (batch.length < size || current >= 100) break;
      current++;
    }
    return all;
  }

  ShareFile _cloudFile(Map<String, dynamic> item, String cookie) {
    final file = ShareFile.fromJson(item);
    final raw = '${item['thumbnail'] ?? ''}'.trim();
    FileThumbnail? thumbnail;
    if (raw.startsWith('https://')) {
      final host = Uri.tryParse(raw)?.host ?? '';
      thumbnail = FileThumbnail(
        url: raw,
        headers: {
          'User-Agent': QuarkConstants.apiUserAgent,
          'Referer': 'https://pan.quark.cn/',
          if (host == QuarkConstants.thumbnailHost) 'Cookie': cookie,
        },
      );
    }
    return ShareFile(
      fid: file.fid,
      name: file.name,
      size: file.size,
      isDir: file.isDir,
      fidToken: file.fidToken,
      updatedAt: file.updatedAt,
      parentFid: file.parentFid,
      thumbnail: thumbnail,
    );
  }

  /// 个人网盘取直链。
  Future<DownloadLink> getCloudDownloadLink({
    required String fid,
    required String cookie,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(QuarkConstants.downloadUrl),
      data: {
        'fids': [fid],
      },
      options: Options(headers: _jsonHeaders(cookie)),
    );
    final json = _decode(response);
    final code = (json['code'] as num?)?.toInt() ?? 0;
    final status = (json['status'] as num?)?.toInt() ?? 0;
    if (status != 200 && code != 0) {
      final message = '${json['message'] ?? ''}'.trim();
      throw QuarkApiException(message.isEmpty ? '获取下载直链失败' : message, code);
    }
    return _linkFromDownloadJson(json, fid);
  }

  /// 创建目录，返回新目录 fid。
  Future<String> createFolder({
    required String name,
    required String parentFid,
    required String cookie,
  }) async {
    final data = await _postJson(QuarkConstants.fileUrl, {
      'pdir_fid': parentFid,
      'file_name': name,
      'dir_path': '',
      'dir_init_lock': false,
    }, cookie: cookie);
    final fid = '${data['fid'] ?? ''}';
    if (fid.isEmpty) throw const QuarkApiException('创建文件夹失败');
    return fid;
  }

  /// 重命名文件。
  Future<void> renameFile({
    required String fid,
    required String newName,
    required String cookie,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(QuarkConstants.renameUrl),
      data: {'fid': fid, 'file_name': newName},
      options: Options(headers: _jsonHeaders(cookie)),
    );
    final json = _decode(response);
    if (((json['status'] as num?)?.toInt() ?? 0) != 200) {
      throw QuarkApiException(
        '${json['message'] ?? '重命名失败'}',
        (json['code'] as num?)?.toInt(),
      );
    }
  }

  /// 移动文件到目录，返回 task_id。
  Future<String> moveFiles({
    required List<String> fids,
    required String toPdirFid,
    required String cookie,
  }) async {
    final data = await _postJson(QuarkConstants.moveUrl, {
      'action_type': 1,
      'to_pdir_fid': toPdirFid,
      'filelist': fids,
      'exclude_fids': <String>[],
    }, cookie: cookie);
    final taskId = '${data['task_id'] ?? ''}';
    if (taskId.isEmpty) throw const QuarkApiException('移动失败');
    return taskId;
  }

  /// 删除文件，返回 task_id。
  Future<String> deleteFiles({
    required List<String> fids,
    required String cookie,
  }) async {
    final data = await _postJson(QuarkConstants.deleteUrl, {
      'action_type': 2,
      'filelist': fids,
      'exclude_fids': <String>[],
    }, cookie: cookie);
    final taskId = '${data['task_id'] ?? ''}';
    if (taskId.isEmpty) throw const QuarkApiException('删除失败');
    return taskId;
  }

  /// 转存分享文件到个人网盘，返回异步 task_id。
  Future<String> saveShareFile({
    required String shareId,
    required String stoken,
    required String pdirFid,
    required String fid,
    required String fidToken,
    required String toPdirFid,
    required String cookie,
  }) async {
    final data = await _postJson(QuarkConstants.shareSaveUrl, {
      'pwd_id': shareId,
      'stoken': stoken,
      'pdir_fid': pdirFid,
      'to_pdir_fid': toPdirFid,
      'fid_list': [fid],
      'fid_token_list': [fidToken],
      'scene': 'link',
    }, cookie: cookie);
    final taskId = '${data['task_id'] ?? ''}';
    if (taskId.isEmpty) throw const QuarkApiException('转存失败');
    return taskId;
  }

  /// 轮询转存任务，返回转存后的新 fid。
  Future<String> pollTask({
    required String taskId,
    required String cookie,
  }) async {
    final uri = Uri.parse(
      '${QuarkConstants.taskUrl}&task_id=${Uri.encodeQueryComponent(taskId)}&retry_index=0',
    );
    for (var i = 0; i < 10; i++) {
      try {
        final response = await _dio.getUri(
          uri,
          options: Options(headers: _shareHeaders(cookie)),
        );
        final json = _decode(response);
        if (((json['status'] as num?)?.toInt() ?? 0) == 200) {
          final data = json['data'];
          if (data is Map<String, dynamic>) {
            final finished =
                ((data['finished_at'] as num?)?.toInt() ?? 0) > 0 ||
                ((data['status'] as num?)?.toInt() ?? 0) == 2 ||
                ((data['task_status'] as num?)?.toInt() ?? 0) == 2;
            if (finished) {
              final saveAs = data['save_as'];
              if (saveAs is Map<String, dynamic>) {
                final ids = saveAs['save_as_top_fids'];
                if (ids is List && ids.isNotEmpty) {
                  final fid = '${ids.first}';
                  if (fid.isNotEmpty) return fid;
                }
              }
            }
          }
        }
      } catch (_) {
        // 轮询期间网络抖动按未完成处理
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw const QuarkApiException('转存超时，请稍后重试');
  }

  /// 创建分享，返回 share_id。
  Future<String> createShare({
    required List<String> fids,
    required String title,
    required int urlType,
    required String passcode,
    required int expiredType,
    required String cookie,
  }) async {
    final data = await _postJson(QuarkConstants.shareCreateUrl, {
      'fid_list': fids,
      'title': title.isEmpty ? '分享文件' : title,
      'url_type': urlType,
      if (passcode.isNotEmpty) 'passcode': passcode,
      'expired_type': expiredType,
      'support_error_code': ['41060'],
    }, cookie: cookie);
    final taskId = '${data['task_id'] ?? ''}';
    if (taskId.isEmpty) throw const QuarkApiException('创建分享失败');
    return _pollShareTask(taskId, cookie);
  }

  Future<String> _pollShareTask(String taskId, String cookie) async {
    final uri = Uri.parse(
      '${QuarkConstants.taskUrl}&task_id=${Uri.encodeQueryComponent(taskId)}&retry_index=0',
    );
    for (var i = 0; i < 15; i++) {
      try {
        final response = await _dio.getUri(
          uri,
          options: Options(headers: _shareHeaders(cookie)),
        );
        final json = _decode(response);
        if (((json['status'] as num?)?.toInt() ?? 0) == 200) {
          final data = json['data'];
          if (data is Map<String, dynamic>) {
            final finished =
                ((data['finished_at'] as num?)?.toInt() ?? 0) > 0 ||
                ((data['status'] as num?)?.toInt() ?? 0) == 2;
            if (finished) {
              final shareId = '${data['share_id'] ?? ''}';
              if (shareId.isNotEmpty) return shareId;
            }
          }
        }
      } catch (_) {
        // 继续轮询
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw const QuarkApiException('创建分享超时，请稍后重试');
  }

  /// 查询分享链接/提取码。
  Future<ShareInfo> getShareInfo({
    required String shareId,
    required String cookie,
  }) async {
    final data = await _postJson(QuarkConstants.sharePasswordUrl, {
      'share_id': shareId,
    }, cookie: cookie);
    return ShareInfo(
      shareUrl: '${data['share_url'] ?? ''}',
      passcode: '${data['passcode'] ?? ''}',
      pwdId: '${data['pwd_id'] ?? ''}',
      title: '${data['title'] ?? ''}',
      expiredType: (data['expired_type'] as num?)?.toInt() ?? 0,
    );
  }

  /// 刷新会话 Cookie（`__puus` 约 3 小时过期）：剥离后请求 /config，服务端重下发。
  Future<String?> refreshSession({required String cookie}) async {
    if (cookie.isEmpty) return null;
    try {
      final response = await _dio.getUri(
        Uri.parse(QuarkConstants.configUrl),
        options: Options(
          headers: {
            'Cookie': withoutPuus(cookie),
            'User-Agent': QuarkConstants.apiUserAgent,
            'Referer': 'https://pan.quark.cn/',
          },
        ),
      );
      final setCookies = response.headers['set-cookie'] ?? const <String>[];
      return mergeSessionCookies(cookie, setCookies);
    } catch (_) {
      return null;
    }
  }

  /// 空间详情。
  Future<QuotaInfo> getQuota({required String cookie}) async {
    final response = await _dio.getUri(
      Uri.parse(QuarkConstants.memberUrl),
      options: Options(headers: _shareHeaders(cookie)),
    );
    final data = _unwrap(_decode(response));
    return QuotaInfo(
      used: (data['use_capacity'] as num?)?.toInt() ?? 0,
      total: (data['total_capacity'] as num?)?.toInt() ?? 0,
    );
  }

  /// 取「YunX临时转存」根目录 fid，没有就创建。
  Future<String> ensureTempDir({required String cookie}) async {
    final root = await listCloudFiles(
      cookie: cookie,
      pdirFid: QuarkConstants.defaultPdirFid,
    );
    for (final file in root) {
      if (file.isDir && file.name == QuarkConstants.tempDirName) {
        return file.fid;
      }
    }
    return createFolder(
      name: QuarkConstants.tempDirName,
      parentFid: QuarkConstants.defaultPdirFid,
      cookie: cookie,
    );
  }

  // ---------- 上传 ----------

  /// 上传单个文件（对齐 Android 版 QuarkApi.upload）。
  Future<void> upload({
    required UploadIo io,
    required UploadSource source,
    required String parentFid,
    required String cookie,
  }) async {
    await QuarkUpload(
      apiBase: QuarkConstants.apiBase,
      product: 'ucpro',
      origin: 'https://pan.quark.cn',
      userAgent: QuarkConstants.apiUserAgent,
      post: (url, body) => _postJsonRaw(url, body, cookie),
    ).upload(io: io, source: source, parentFid: parentFid);
  }

  void dispose() => _dio.close(force: true);

  // ---------- 内部 ----------

  Map<String, String> _shareHeaders(String cookie) => {
    'User-Agent': QuarkConstants.apiUserAgent,
    'Origin': 'https://pan.quark.cn',
    'Referer': 'https://pan.quark.cn/',
    if (cookie.isNotEmpty) 'Cookie': cookie,
  };

  Map<String, String> _jsonHeaders(String cookie) => {
    'Content-Type': 'application/json',
    'User-Agent': QuarkConstants.apiUserAgent,
    if (cookie.isNotEmpty) 'Cookie': cookie,
  };

  Future<Map<String, dynamic>> _postJson(
    String url,
    Map<String, dynamic> body, {
    String cookie = '',
    bool guest = false,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(url),
      data: body,
      options: Options(
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': QuarkConstants.apiUserAgent,
          if (cookie.isNotEmpty)
            'Cookie': cookie
          else if (guest && _guestCookie.isNotEmpty)
            'Cookie': _guestCookie,
        },
      ),
    );
    final json = _decode(response);
    _mergeGuestCookie(response);
    return _unwrap(json);
  }

  /// 上传链路的原始 POST：不做游客 Cookie 合并，错误统一转成 [UploadException]。
  Future<Map<String, dynamic>> _postJsonRaw(
    String url,
    Map<String, dynamic> body,
    String cookie,
  ) async {
    final Response<dynamic> response;
    try {
      response = await _dio.postUri(
        Uri.parse(url),
        data: body,
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'User-Agent': QuarkConstants.apiUserAgent,
            if (cookie.isNotEmpty) 'Cookie': cookie,
          },
        ),
      );
    } on DioException catch (e) {
      throw UploadException('上传请求失败：${e.message ?? e.type.name}');
    }
    final raw = response.data;
    if (raw == null || (raw is String && raw.isEmpty)) {
      throw const UploadException('请求失败：响应为空');
    }
    final Map<String, dynamic> json;
    try {
      json = _decode(response);
    } on QuarkApiException catch (e) {
      throw UploadException(e.message);
    }
    final status = (json['status'] as num?)?.toInt() ?? 0;
    if (status != 200) {
      final message = '${json['message'] ?? ''}'.trim();
      throw UploadException(message.isEmpty ? '上传请求失败' : message);
    }
    final data = json['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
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
      final message = '${json['message'] ?? ''}'.trim();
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

  DownloadLink _linkFromDownloadJson(Map<String, dynamic> json, String fid) {
    final data = json['data'];
    if (data is! List || data.isEmpty) {
      throw const QuarkApiException('未取到下载直链');
    }
    final item = data.first;
    if (item is! Map<String, dynamic>) {
      throw const QuarkApiException('未取到下载直链');
    }
    final url = '${item['download_url'] ?? ''}';
    if (url.isEmpty) throw const QuarkApiException('未取到下载直链');
    return DownloadLink(
      fid: '${item['fid'] ?? fid}',
      fileName: '${item['file_name'] ?? item['filename'] ?? ''}',
      url: url,
      size: (item['size'] as num?)?.toInt() ?? 0,
      cookie: '',
    );
  }

  String _guestErrorMessage(Map<String, dynamic> json) {
    final code = (json['code'] as num?)?.toInt();
    final message = '${json['message'] ?? ''}'.trim();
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
