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
import 'quark_models.dart';
import 'quark_upload.dart';
import 'session_cookie.dart';
import 'uc_constants.dart';

/// UC 网盘接口（对齐 Android 版 UCApi.kt；与夸克同构，域名/UA/参数不同）。
class UCApi {
  UCApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;
  String _guestCookie = '';

  String get guestCookie => _guestCookie;

  // ---------- 分享解析 ----------

  Future<ShareSession> getShareToken(
    String shareId,
    String? pwd, {
    String cookie = '',
  }) async {
    final data = await _postJson(UCConstants.shareTokenUrl, {
      'pwd_id': shareId,
      'passcode': pwd ?? '',
      'share_for_transfer': true,
    }, cookie: cookie);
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

  Future<List<ShareFile>> listShareFiles({
    required String shareId,
    required String stoken,
    required String dirFid,
    required String cookie,
    int page = 1,
    int size = 50,
  }) async {
    final uri = Uri.parse(
      '${UCConstants.transferShareDetailUrl}'
      '&pwd_id=$shareId&pdir_fid=$dirFid&fetch_file_list=1&passcode='
      '&_page=$page&_size=$size&_fetch_total=1&_fetch_task=1&_fetch_share=1'
      '&_sort=&stoken=${Uri.encodeQueryComponent(stoken)}',
    );
    final response = await _dio.getUri(
      uri,
      options: Options(
        headers: {
          if (cookie.isNotEmpty) 'Cookie': cookie,
          'User-Agent': UCConstants.userAgent,
          'Origin': 'https://fast.uc.cn',
          'Referer': 'https://fast.uc.cn/',
        },
      ),
    );
    final data = _unwrap(_decode(response));
    final detail = data['detail_info'];
    final list = data['list'] ?? (detail is Map ? detail['list'] : null);
    if (list is! List) return const [];
    return [
      for (final item in list)
        if (item is Map<String, dynamic>) ShareFile.fromJson(item),
    ];
  }

  /// 登录态分享取链：UC 官方不需要先转存。
  Future<DownloadLink> getShareDownloadLink({
    required String fid,
    required String fidToken,
    required String stoken,
    required String pwdId,
    required String cookie,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(UCConstants.downloadUrl),
      data: {
        'fids': [fid],
        'pwd_id': pwdId,
        'stoken': stoken,
        'fids_token': [fidToken],
      },
      options: Options(
        headers: {
          if (cookie.isNotEmpty) 'Cookie': cookie,
          'User-Agent': UCConstants.userAgent,
          'Content-Type': 'application/json',
        },
      ),
    );
    return _parseLink(_decode(response), fid);
  }

  /// 游客分享取链：uc-cloud-drive UA + Sec-Ch-Ua，响应下发 __pugs。
  Future<DownloadLink> getGuestShareDownloadLink({
    required String fid,
    required String fidToken,
    required String stoken,
    required String pwdId,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(UCConstants.downloadUrl),
      data: {
        'fids': [fid],
        'pwd_id': pwdId,
        'stoken': stoken,
        'fids_token': [fidToken],
      },
      options: Options(
        headers: {
          if (_guestCookie.isNotEmpty) 'Cookie': _guestCookie,
          'User-Agent': UCConstants.guestUa,
          'Sec-Ch-Ua': UCConstants.guestSecChUa,
          'Content-Type': 'application/json',
        },
      ),
    );
    final responseCookie = _pugsFromSetCookies(response);
    if (responseCookie != null) _guestCookie = responseCookie;
    final json = _decode(response);
    final code = (json['code'] as num?)?.toInt() ?? 0;
    final status = (json['status'] as num?)?.toInt() ?? 0;
    if (status != 200 && code != 0) {
      throw QuarkApiException(_guestMessage(code, json), code);
    }
    final link = _linkFromJson(json, fid);
    return DownloadLink(
      fid: link.fid,
      fileName: link.fileName,
      url: link.url,
      size: link.size,
      cookie: responseCookie ?? _guestCookie,
    );
  }

  /// 分享视频原画预览（绕过非会员视频下载被替换成宣传片）。
  Future<DownloadLink?> getVideoPreview({
    required String pwdId,
    required String stoken,
    required String fid,
    required String fidToken,
    required String cookie,
  }) async {
    final uri = Uri.parse(
      '${UCConstants.videoPreviewUrl}?pr=UCBrowser&fr=h5'
      '&pwd_id=${Uri.encodeQueryComponent(pwdId)}'
      '&stoken=${Uri.encodeQueryComponent(stoken)}'
      '&fid=${Uri.encodeQueryComponent(fid)}'
      '&fid_token=${Uri.encodeQueryComponent(fidToken)}',
    );
    try {
      final response = await _dio.getUri(
        uri,
        options: Options(
          headers: {
            if (cookie.isNotEmpty) 'Cookie': cookie,
            'User-Agent': UCConstants.userAgent,
            'Origin': UCConstants.webOrigin,
            'Referer': UCConstants.downloadReferer,
          },
        ),
      );
      final json = _decode(response);
      if (((json['status'] as num?)?.toInt() ?? 0) != 200 &&
          ((json['code'] as num?)?.toInt() ?? 0) != 0) {
        return null;
      }
      final data = json['data'];
      if (data is! Map<String, dynamic>) return null;
      final playInfo = data['play_info'];
      if (playInfo is! Map<String, dynamic>) return null;
      final url = '${playInfo['url'] ?? ''}';
      if (url.isEmpty) return null;
      return DownloadLink(
        fid: fid,
        fileName: '',
        url: url,
        size: (playInfo['size'] as num?)?.toInt() ?? 0,
        cookie: '',
      );
    } catch (_) {
      return null;
    }
  }

  /// 转码播放流：绕过非会员视频被下载成宣传片的问题。
  Future<UcPlayLink?> getPlayLink({
    required String fid,
    required String cookie,
  }) async {
    for (final url in [
      UCConstants.playUrl,
      '${UCConstants.apiBase}/1/clouddrive/file/v2/play/project',
    ]) {
      final result = await _playProject(url, fid, cookie);
      if (result != null) return result;
    }
    return null;
  }

  Future<UcPlayLink?> _playProject(
    String url,
    String fid,
    String cookie,
  ) async {
    try {
      final response = await _dio.postUri(
        Uri.parse(url),
        data: jsonEncode({
          'fid': fid,
          'resolutions': 'low,normal,high,super,2k,4k',
          'supports': 'fmp4_av,m3u8,dolby_vision',
        }),
        options: Options(
          headers: {
            if (cookie.isNotEmpty) 'Cookie': cookie,
            'User-Agent': UCConstants.userAgent,
            'Content-Type': 'application/json;charset=UTF-8',
            'Origin': UCConstants.webOrigin,
            'Referer': UCConstants.downloadReferer,
          },
        ),
      );
      final json = _decode(response);
      if (((json['status'] as num?)?.toInt() ?? 0) != 200 &&
          ((json['code'] as num?)?.toInt() ?? 0) != 0) {
        return null;
      }
      final data = json['data'];
      if (data is! Map<String, dynamic>) return null;
      final list = data['video_list'];
      if (list is! List) return null;
      for (final raw in list) {
        if (raw is! Map) continue;
        final info = raw['video_info'];
        if (info is! Map) continue;
        final url = '${info['url'] ?? ''}';
        if (url.isEmpty) continue;
        final format = '${info['format'] ?? ''}';
        return UcPlayLink(
          url: url,
          resolution: '${info['resolution'] ?? ''}',
          isHls: url.contains('.m3u8') || format.toLowerCase().contains('m3u8'),
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // ---------- 个人网盘 ----------

  Future<List<ShareFile>> listCloudFiles({
    required String cookie,
    String pdirFid = UCConstants.defaultPdirFid,
    int size = 100,
  }) async {
    final all = <ShareFile>[];
    var page = 1;
    while (true) {
      final uri = Uri.parse(
        '${UCConstants.cloudFileSortUrl}'
        '&pdir_fid=$pdirFid&_page=$page&_size=$size'
        '&_fetch_total=1&_fetch_sub_dirs=0'
        '&_sort=file_type%3Aasc%2Cupdated_at%3Adesc',
      );
      final response = await _dio.getUri(
        uri,
        options: Options(
          headers: {
            'Cookie': cookie,
            'User-Agent': UCConstants.cloudUa,
            'Origin': UCConstants.webOrigin,
            'Referer': UCConstants.downloadReferer,
          },
        ),
      );
      final data = _unwrap(_decode(response));
      final list = data['list'];
      final batch = <ShareFile>[
        if (list is List)
          for (final item in list)
            if (item is Map<String, dynamic>) _cloudFile(item, cookie),
      ];
      all.addAll(batch);
      if (batch.length < size || page >= 100) break;
      page++;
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
          'User-Agent': UCConstants.cloudUa,
          'Referer': UCConstants.downloadReferer,
          'Origin': UCConstants.webOrigin,
          if (host == UCConstants.thumbnailHost) 'Cookie': cookie,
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

  /// 个人网盘取链主通道：与 Kotlin 版 `UCApi.getDownloadLink` 一致，
  /// 走带 `entry=ft&fr=pc&pr=UCBrowser` 的官方下载接口。
  Future<DownloadLink> getDownloadLink({
    required String fid,
    required String cookie,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(UCConstants.downloadUrl),
      data: {
        'fids': [fid],
      },
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'Cookie': cookie,
          'User-Agent': UCConstants.userAgent,
          'Content-Type': 'application/json',
        },
      ),
    );
    return _parseLink(_decode(response), fid);
  }

  Future<DownloadLink> getCloudDownloadLink({
    required String fid,
    required String cookie,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(UCConstants.cloudDownloadUrl),
      data: {
        'fids': [fid],
      },
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'Cookie': cookie,
          'User-Agent': UCConstants.cloudUa,
          'Origin': UCConstants.webOrigin,
          'Referer': UCConstants.downloadReferer,
          'Content-Type': 'application/json;charset=UTF-8',
        },
      ),
    );
    return _parseLink(_decode(response), fid);
  }

  Future<String> createFolder({
    required String name,
    required String parentFid,
    required String cookie,
  }) async {
    final data = await _postJson(UCConstants.fileUrl, {
      'pdir_fid': parentFid,
      'file_name': name,
      'dir_path': '',
      'dir_init_lock': false,
    }, cookie: cookie);
    final fid = '${data['fid'] ?? ''}';
    if (fid.isEmpty) throw const QuarkApiException('创建文件夹失败');
    return fid;
  }

  Future<void> renameFile({
    required String fid,
    required String newName,
    required String cookie,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(UCConstants.renameUrl),
      data: {'fid': fid, 'file_name': newName},
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': UCConstants.userAgent,
          'Content-Type': 'application/json',
        },
      ),
    );
    final json = _decode(response);
    if (((json['status'] as num?)?.toInt() ?? 0) != 200) {
      throw QuarkApiException(
        '${json['message'] ?? '重命名失败'}',
        (json['code'] as num?)?.toInt(),
      );
    }
  }

  Future<String> moveFiles({
    required List<String> fids,
    required String toPdirFid,
    required String cookie,
  }) async {
    final data = await _postJson(UCConstants.moveUrl, {
      'action_type': 1,
      'to_pdir_fid': toPdirFid,
      'filelist': fids,
      'exclude_fids': <String>[],
    }, cookie: cookie);
    final taskId = '${data['task_id'] ?? ''}';
    if (taskId.isEmpty) throw const QuarkApiException('移动失败');
    return taskId;
  }

  Future<String> deleteFiles({
    required List<String> fids,
    required String cookie,
  }) async {
    final data = await _postJson(UCConstants.deleteUrl, {
      'action_type': 2,
      'filelist': fids,
      'exclude_fids': <String>[],
    }, cookie: cookie);
    final taskId = '${data['task_id'] ?? ''}';
    if (taskId.isEmpty) throw const QuarkApiException('删除失败');
    return taskId;
  }

  Future<String> saveShareFile({
    required String shareId,
    required String stoken,
    required String pdirFid,
    required String fid,
    required String fidToken,
    required String toPdirFid,
    required String cookie,
  }) async {
    final data = await _postJson(UCConstants.saveUrl, {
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

  Future<String> pollTask({
    required String taskId,
    required String cookie,
  }) async {
    final uri = Uri.parse(
      '${UCConstants.taskUrl}&task_id=${Uri.encodeQueryComponent(taskId)}&retry_index=0',
    );
    for (var i = 0; i < 10; i++) {
      try {
        final response = await _dio.getUri(
          uri,
          options: Options(
            headers: {'Cookie': cookie, 'User-Agent': UCConstants.userAgent},
          ),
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
        // 继续轮询
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw const QuarkApiException('转存超时，请稍后重试');
  }

  Future<String> createShare({
    required List<String> fids,
    required String title,
    required int urlType,
    required String passcode,
    required int expiredType,
    required String cookie,
  }) async {
    final data = await _postJson(UCConstants.shareCreateUrl, {
      'fid_list': fids,
      'title': title.isEmpty ? '分享文件' : title,
      'url_type': urlType,
      'expired_type': expiredType,
      'public_search': passcode.isNotEmpty ? 0 : 1,
      if (passcode.isNotEmpty) 'passcode': passcode,
    }, cookie: cookie);
    final taskId = '${data['task_id'] ?? ''}';
    if (taskId.isEmpty) throw const QuarkApiException('创建分享失败');
    return _pollShareTask(taskId, cookie);
  }

  Future<String> _pollShareTask(String taskId, String cookie) async {
    final uri = Uri.parse(
      '${UCConstants.taskUrl}&task_id=${Uri.encodeQueryComponent(taskId)}&retry_index=0',
    );
    for (var i = 0; i < 15; i++) {
      try {
        final response = await _dio.getUri(
          uri,
          options: Options(
            headers: {'Cookie': cookie, 'User-Agent': UCConstants.userAgent},
          ),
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

  Future<ShareInfo> getShareInfo({
    required String shareId,
    required String cookie,
  }) async {
    final data = await _postJson(UCConstants.shareInfoUrl, {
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
        Uri.parse(UCConstants.configUrl),
        options: Options(
          headers: {
            'Cookie': withoutPuus(cookie),
            'User-Agent': UCConstants.userAgent,
            'Referer': UCConstants.downloadReferer,
          },
        ),
      );
      final setCookies = response.headers['set-cookie'] ?? const <String>[];
      return mergeSessionCookies(cookie, setCookies);
    } catch (_) {
      return null;
    }
  }

  Future<QuotaInfo> getQuota({required String cookie}) async {
    final response = await _dio.getUri(
      Uri.parse(UCConstants.memberUrl),
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': UCConstants.cloudUa,
          'Origin': UCConstants.webOrigin,
          'Referer': UCConstants.downloadReferer,
        },
      ),
    );
    final data = _unwrap(_decode(response));
    return QuotaInfo(
      used: (data['use_capacity'] as num?)?.toInt() ?? 0,
      total: (data['total_capacity'] as num?)?.toInt() ?? 0,
    );
  }

  Future<String> ensureTempDir({required String cookie}) async {
    final root = await listCloudFiles(cookie: cookie);
    for (final file in root) {
      if (file.isDir && file.name == UCConstants.tempDirName) return file.fid;
    }
    return createFolder(
      name: UCConstants.tempDirName,
      parentFid: UCConstants.defaultPdirFid,
      cookie: cookie,
    );
  }

  // ---------- 上传 ----------

  /// 上传单个文件（对齐 Android 版 UCApi.upload）。
  Future<void> upload({
    required UploadIo io,
    required UploadSource source,
    required String parentFid,
    required String cookie,
  }) async {
    await QuarkUpload(
      apiBase: UCConstants.apiBase,
      product: 'UCBrowser',
      origin: UCConstants.webOrigin,
      userAgent: UCConstants.userAgent,
      post: (url, body) => _postJsonRaw(url, body, cookie),
    ).upload(io: io, source: source, parentFid: parentFid);
  }

  void dispose() => _dio.close(force: true);

  // ---------- 内部 ----------

  Future<Map<String, dynamic>> _postJson(
    String url,
    Map<String, dynamic> body, {
    String cookie = '',
  }) async {
    final response = await _dio.postUri(
      Uri.parse(url),
      data: body,
      options: Options(
        headers: {
          if (cookie.isNotEmpty) 'Cookie': cookie,
          'User-Agent': UCConstants.userAgent,
          'Content-Type': 'application/json',
        },
      ),
    );
    return _unwrap(_decode(response));
  }

  /// 上传链路的原始 POST：错误统一转成 [UploadException]。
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
            'User-Agent': UCConstants.userAgent,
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

  DownloadLink _parseLink(Map<String, dynamic> json, String fid) {
    final status = (json['status'] as num?)?.toInt() ?? 0;
    final code = (json['code'] as num?)?.toInt() ?? 0;
    if (status != 200 && code != 0) {
      final message = '${json['message'] ?? ''}'.trim();
      throw QuarkApiException(message.isEmpty ? '获取下载直链失败' : message, code);
    }
    return _linkFromJson(json, fid);
  }

  DownloadLink _linkFromJson(Map<String, dynamic> json, String fid) {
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

  String _guestMessage(int code, Map<String, dynamic> json) {
    final message = '${json['message'] ?? ''}'.trim();
    return switch (code) {
      UCConstants.codeLoginRequired => '该分享需要登录后才能下载',
      UCConstants.codeGuestSizeLimit => '文件超出游客下载大小上限，登录后可下载更大的文件',
      14001 => '分享已失效',
      41020 => '分享令牌已过期，请重新解析',
      _ => message.isEmpty ? '获取下载直链失败' : message,
    };
  }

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
}

/// UC 转码播放地址。
class UcPlayLink {
  const UcPlayLink({
    required this.url,
    required this.resolution,
    required this.isHls,
  });

  final String url;
  final String resolution;
  final bool isHls;
}
