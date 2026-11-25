/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:math';

import 'package:dio/dio.dart';

import 'http_client.dart';
import 'quark_models.dart';

/// 123 云盘接口（严格对齐 Android 版 Pan123Api.kt 的分享/个人盘部分）。
class Pan123Api {
  Pan123Api({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;
  final Random _random = Random();

  static const String apiBase = 'https://yun.123pan.cn';
  static const String downloadBase = 'https://www.123865.com';
  static const String webUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/127.0.0.0 Safari/537.36';
  static const String dartUserAgent = 'Dart/3.12 (dart:io)';
  static const String downloadReferer = 'https://yun.123pan.cn/';
  static const String signTable = 'adefghlmyijnopkqrstubcvwzs';
  static const int signOffsetSeconds = 57600;
  static const String expirationForever = '2099-12-12T08:00:00+08:00';

  static const String shareGetUrl = '$apiBase/b/api/share/get';
  static const String shareDownloadInfoUrl =
      '$downloadBase/b/api/share/download/info';
  static const String fileListUrl = '$apiBase/b/api/file/list/new';
  static const String fileDownloadInfoUrl = '$apiBase/api/file/download_info';
  static const String fileTrashUrl = '$apiBase/b/api/file/trash';
  static const String fileRenameUrl = '$apiBase/b/api/file/rename';
  static const String fileModPidUrl = '$apiBase/b/api/file/mod_pid';
  static const String fileUploadRequestUrl =
      '$apiBase/b/api/file/upload_request';
  static const String shareCreateUrl = '$apiBase/b/api/share/create';
  static const String userInfoUrl = '$apiBase/b/api/user/info';

  /// 123 的登录设备标识：32 位十六进制，不参与签名；同一实例内保持不变。
  late final String loginUuid = List.generate(
    32,
    (_) => '0123456789abcdef'[_random.nextInt(16)],
  ).join();

  // ---------- 签名 ----------

  /// 生成 `auth-key` / `auth-value`（文档 §6.2）。
  (String, String) makeSign(String path, {int? timestamp}) {
    final ts = timestamp ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final shifted = DateTime.fromMillisecondsSinceEpoch(
      (ts + signOffsetSeconds) * 1000,
      isUtc: true,
    );
    String two(int v) => v.toString().padLeft(2, '0');
    final minute =
        '${shifted.year}${two(shifted.month)}${two(shifted.day)}'
        '${two(shifted.hour)}${two(shifted.minute)}';
    final substituted = [
      for (final char in minute.split('')) signTable[int.parse(char)],
    ].join();
    final authKey = _crc32Hex(substituted);
    final random = _random.nextInt(10000000);
    final data = '$ts|$random|$path|web|3|$authKey';
    return (authKey, '$ts-$random-${_crc32Hex(data)}');
  }

  static int _crc32(String input) {
    var crc = 0xffffffff;
    for (final byte in utf8.encode(input)) {
      crc ^= byte;
      for (var i = 0; i < 8; i++) {
        crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
        crc &= 0xffffffff;
      }
    }
    return (crc ^ 0xffffffff) & 0xffffffff;
  }

  static String _crc32Hex(String input) => _crc32(input).toRadixString(16);

  // ---------- 分享列表（匿名） ----------

  Future<(List<ShareFile>, String?)> getShareFiles({
    required String shareKey,
    required String sharePwd,
    required String parentFileId,
    required String next,
    required int page,
  }) async {
    final uri = Uri.parse(shareGetUrl).replace(
      queryParameters: {
        'limit': '100',
        'next': next,
        'orderBy': 'file_name',
        'orderDirection': 'asc',
        'shareKey': shareKey,
        'ParentFileId': parentFileId,
        'Page': '$page',
        if (sharePwd.isNotEmpty) 'SharePwd': sharePwd,
      },
    );
    final response = await _dio.getUri(
      uri,
      options: Options(
        headers: {'User-Agent': dartUserAgent},
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    _checkOk(json, '获取文件列表失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) return (const <ShareFile>[], null);
    if (data['Expired'] == true) throw const Pan123Exception('分享已失效');
    final files = _parseInfoList(data);
    final nextCursor = '${data['Next'] ?? ''}';
    return (files, nextCursor == '-1' ? null : nextCursor);
  }

  /// 分享取下载信息（需登录 + 签名）。
  Future<DownloadLink> getShareDownloadLink({
    required String shareKey,
    required ShareFile file,
    required String token,
  }) async {
    final (s3KeyFlag, etag, _) = _decodeToken(file.fidToken);
    final json = await _postAuth(
      shareDownloadInfoUrl,
      '/b/api/share/download/info',
      {
        'ShareKey': shareKey,
        'FileID': int.tryParse(file.fid) ?? 0,
        'S3KeyFlag': s3KeyFlag,
        'Size': file.size,
        'Etag': etag,
      },
      token,
      platform: 'android',
      appVersion: '39',
    );
    _checkOk(json, '获取下载直链失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const Pan123Exception('未返回下载信息');
    }
    final raw = '${data['DownloadURL'] ?? data['DownloadUrl'] ?? ''}';
    if (raw.isEmpty) throw const Pan123Exception('未返回下载地址');
    final decoded = _decodeDownloadUrl(raw) ?? raw;
    final realUrl = await _followRedirectUrl(decoded);
    return DownloadLink(
      fid: file.fid,
      fileName: file.name,
      url: realUrl,
      size: file.size,
      cookie: '',
    );
  }

  // ---------- 个人盘 ----------

  Future<List<ShareFile>> listCloudFiles({
    required String parentFileId,
    required String token,
  }) async {
    final all = <ShareFile>[];
    var next = '0';
    for (var page = 0; page < 200; page++) {
      final uri = Uri.parse(fileListUrl).replace(
        queryParameters: {
          'driveId': '0',
          'limit': '100',
          'next': next,
          'orderBy': 'update_time',
          'orderDirection': 'desc',
          'parentFileId': parentFileId,
          'trashed': 'false',
          'SearchData': '',
          'Page': '1',
          'OnlyLookAbnormalFile': '0',
          'event': 'homeListFile',
          'operateType': '1',
          'inDirectSpace': 'false',
        },
      );
      final json = await _getAuth(
        uri.toString(),
        '/b/api/file/list/new',
        token,
      );
      _checkOk(json, '获取文件列表失败');
      final data = json['data'];
      if (data is! Map<String, dynamic>) break;
      all.addAll(_parseInfoList(data));
      final cursor = '${data['Next'] ?? ''}';
      if (cursor == '-1') break;
      next = cursor;
    }
    return all;
  }

  /// 个人盘取直链。
  Future<DownloadLink> getDownloadLink({
    required ShareFile file,
    required String token,
  }) async {
    final (s3KeyFlag, etag, _) = _decodeToken(file.fidToken);
    final json = await _postAuth(
      fileDownloadInfoUrl,
      '/api/file/download_info',
      {
        'driveId': 0,
        'etag': etag,
        'fileId': int.tryParse(file.fid) ?? 0,
        's3keyFlag': s3KeyFlag,
        'type': 0,
        'fileName': file.name,
        'size': file.size,
      },
      token,
    );
    _checkOk(json, '获取下载直链失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const Pan123Exception('未返回下载信息');
    }
    final raw = '${data['DownloadUrl'] ?? data['DownloadURL'] ?? ''}';
    if (raw.isEmpty) throw const Pan123Exception('未返回下载地址');
    final decoded = _decodeDownloadUrl(raw) ?? raw;
    return DownloadLink(
      fid: file.fid,
      fileName: file.name,
      url: await _followRedirectUrl(decoded),
      size: file.size,
      cookie: '',
    );
  }

  Future<String> createDir({
    required String parentFileId,
    required String name,
    required String token,
  }) async {
    final json = await _postAuth(
      fileUploadRequestUrl,
      '/b/api/file/upload_request',
      {
        'driveId': 0,
        'parentFileId': int.tryParse(parentFileId) ?? 0,
        'fileName': name,
        'size': 0,
        'type': 1,
        'etag': '',
        'duplicate': 1,
        'NotReuse': true,
        'RequestSource': null,
      },
      token,
    );
    _checkOk(json, '创建文件夹失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const Pan123Exception('123 云盘未返回文件夹 ID');
    }
    final info = data['Info'];
    final id = info is Map
        ? '${info['FileId'] ?? ''}'
        : '${data['FileId'] ?? data['fileId'] ?? ''}';
    if (id.isEmpty || id == '0') {
      throw const Pan123Exception('123 云盘未返回文件夹 ID');
    }
    return id;
  }

  /// 保存分享到个人网盘（mshare 子域，无需签名），返回 (taskID, shareId)。
  Future<(int, String)> copySave({
    required String shareKey,
    required String sharePwd,
    required ShareFile file,
    required String toDirFid,
    required String token,
  }) async {
    final (s3KeyFlag, etag, storageNode) = _decodeToken(file.fidToken);
    final shareId = s3KeyFlag.split('-').first;
    if (shareId.isEmpty) {
      throw const Pan123Exception('123 云盘分享 ID 缺失');
    }
    final body = {
      'fileList': [
        {
          'fileID': int.tryParse(file.fid) ?? 0,
          'fileId': int.tryParse(file.fid) ?? 0,
          'size': file.size,
          'etag': etag,
          'type': file.isDir ? 1 : 0,
          'parentFileID': int.tryParse(toDirFid) ?? 0,
          'parentFileId': int.tryParse(toDirFid) ?? 0,
          'fileName': file.name,
          'driveID': 0,
          'driveId': 0,
          's3keyFlag': s3KeyFlag,
          'S3KeyFlag': s3KeyFlag,
          'StorageNode': storageNode,
        },
      ],
      'shareKey': shareKey,
      'sharePwd': sharePwd,
      'currentLevel': 1,
      'superAdmin': null,
    };
    final response = await _dio.postUri(
      Uri.parse(
        'https://$shareId.mshare.123pan.cn/b/api/restful/goapi/v1/file/copy/save',
      ),
      data: jsonEncode(body),
      options: Options(
        headers: {
          'Authorization': 'Bearer $token',
          'LoginUuid': loginUuid,
          'platform': 'web',
          'Content-Type': 'application/json;charset=UTF-8',
          'User-Agent': dartUserAgent,
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    _checkOk(json, '转存失败');
    final data = json['data'];
    final taskId = data is Map ? _int(data['taskID']) : 0;
    if (taskId == 0) throw const Pan123Exception('转存失败：未返回任务 ID');
    return (taskId, shareId);
  }

  /// 轮询转存任务，返回新文件 ID。
  Future<String> pollCopySave({
    required int taskId,
    required String shareId,
    required String token,
  }) async {
    for (var i = 0; i < 15; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      final response = await _dio.getUri(
        Uri.parse(
          'https://$shareId.mshare.123pan.cn/b/api/restful/goapi/v1/file/copy/save/get?taskID=$taskId',
        ),
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'LoginUuid': loginUuid,
            'platform': 'web',
            'User-Agent': dartUserAgent,
          },
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      );
      final json = _decode(response);
      if (_int(json['code']) != 0) {
        final message = '${json['message'] ?? ''}';
        if (message.isNotEmpty) {
          throw Pan123Exception('转存失败：$message');
        }
        continue;
      }
      final data = json['data'];
      if (data is! Map<String, dynamic>) continue;
      final status = _int(data['status']);
      final state = '${data['state'] ?? ''}'.toLowerCase();
      final done =
          data['finished'] == true ||
          status == 2 ||
          status == 3 ||
          state == 'success' ||
          state == 'done' ||
          state == '2' ||
          data.containsKey('fileId') ||
          data.containsKey('FileId') ||
          data.containsKey('newFileId');
      if (done) {
        final id = _firstNonEmpty([
          '${data['newFileId'] ?? ''}',
          '${data['FileId'] ?? ''}',
          '${data['fileId'] ?? ''}',
          '$taskId',
        ]);
        return id;
      }
    }
    throw const Pan123Exception('转存超时，请稍后重试');
  }

  Future<void> renameFile({
    required ShareFile file,
    required String newName,
    required String token,
  }) async {
    final json = await _postAuth(fileRenameUrl, '/b/api/file/rename', {
      'driveId': 0,
      'fileId': int.tryParse(file.fid) ?? 0,
      'fileName': newName,
      'duplicate': 1,
      'event': 'fileRename',
      'operatePlace': 'right',
      'RequestSource': null,
    }, token);
    _checkOk(json, '重命名失败');
  }

  Future<void> moveFiles({
    required List<ShareFile> files,
    required String toParentFileId,
    required String token,
  }) async {
    final json = await _postAuth(fileModPidUrl, '/b/api/file/mod_pid', {
      'fileIdList': [
        for (final file in files) {'FileId': int.tryParse(file.fid) ?? 0},
      ],
      'parentFileId': int.tryParse(toParentFileId) ?? 0,
      'event': 'fileMove',
      'operatePlace': 1,
      'RequestSource': null,
    }, token);
    _checkOk(json, '移动失败');
  }

  Future<void> deleteFiles({
    required List<ShareFile> files,
    required String token,
  }) async {
    final json = await _postAuth(fileTrashUrl, '/b/api/file/trash', {
      'driveId': 0,
      'fileTrashInfoList': [
        for (final file in files)
          {
            'FileId': int.tryParse(file.fid) ?? 0,
            'FileName': file.name,
            'Type': file.isDir ? 1 : 0,
            'Size': file.size,
            'S3KeyFlag': _decodeToken(file.fidToken).$1,
            'Etag': _decodeToken(file.fidToken).$2,
          },
      ],
      'operation': true,
      'event': 'intoRecycle',
      'operatePlace': 1,
      'safeBox': false,
    }, token);
    _checkOk(json, '删除失败');
  }

  Future<ShareInfo> createShare({
    required List<ShareFile> files,
    required String shareName,
    required String expiration,
    required String sharePwd,
    required String token,
  }) async {
    final ids = [for (final file in files) int.tryParse(file.fid) ?? 0];
    final json = await _postAuth(shareCreateUrl, '/b/api/share/create', {
      'driveId': 0,
      'expiration': expiration,
      'fileIdList': ids.length == 1 ? ids.first : ids,
      'shareName': shareName,
      'event': 'shareCreate',
      'fileNum': ids.length,
      'shareModality': 4,
      'trafficLimitSwitch': 1,
      'trafficLimit': 0,
      'trafficSwitch': 1,
      'fillPwdSwitch': 0,
      if (sharePwd.isNotEmpty) 'sharePwd': sharePwd,
    }, token);
    _checkOk(json, '创建分享失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const Pan123Exception('创建分享失败：响应缺少数据');
    }
    final shareKey = '${data['ShareKey'] ?? ''}';
    if (shareKey.isEmpty) {
      throw const Pan123Exception('创建分享失败：缺少 ShareKey');
    }
    final linkList = data['shareLinkList'];
    String? url;
    if (linkList is Map<String, dynamic>) {
      final list = linkList['list'];
      if (list is List && list.isNotEmpty) url = '${list.first}';
      if (url == null || url.isEmpty) {
        final standby = '${linkList['standBy'] ?? ''}';
        if (standby.isNotEmpty) url = standby;
      }
    }
    return ShareInfo(
      shareUrl: url == null || url.isEmpty
          ? 'https://www.123pan.com/s/$shareKey'
          : url,
      passcode: sharePwd,
      pwdId: shareKey,
      title: shareName,
      expiredType: 0,
    );
  }

  Future<QuotaInfo> getQuota({required String token}) async {
    final json = await _getAuth(userInfoUrl, '/b/api/user/info', token);
    _checkOk(json, '获取空间信息失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const Pan123Exception('获取空间信息失败');
    }
    return QuotaInfo(
      used: _int(data['SpaceUsed']),
      total: _int(data['SpacePermanent']) + _int(data['SpaceTemp']),
    );
  }

  void dispose() => _dio.close(force: true);

  // ---------- 内部 ----------

  List<ShareFile> _parseInfoList(Map<String, dynamic> data) {
    final list = data['InfoList'];
    if (list is! List) return const [];
    return [
      for (final item in list)
        if (item is Map<String, dynamic>) _parseInfo(item),
    ];
  }

  ShareFile _parseInfo(Map<String, dynamic> item) {
    final type = _int(item['Type']);
    final downloadUrl = '${item['DownloadUrl'] ?? ''}';
    final platformThumb = '${item['Thumbnail'] ?? ''}';
    return ShareFile(
      fid: '${item['FileId'] ?? ''}',
      name: '${item['FileName'] ?? ''}',
      size: _int(item['Size']),
      isDir: type == 1,
      fidToken:
          '${item['S3KeyFlag'] ?? ''}|${item['Etag'] ?? ''}|${item['StorageNode'] ?? ''}',
      updatedAt: '${item['UpdateAt'] ?? ''}',
      parentFid: '${item['ParentFileId'] ?? ''}',
      thumbnail: _thumbnail(downloadUrl, platformThumb),
    );
  }

  FileThumbnail? _thumbnail(String downloadUrl, String platformThumb) {
    final provided = platformThumb.trim();
    if (provided.startsWith('https://')) {
      return FileThumbnail(url: provided);
    }
    final url = downloadUrl.trim();
    if (!url.startsWith('https://')) return null;
    final fragment = url.contains('#') ? url.substring(url.indexOf('#')) : '';
    final body = url.contains('#') ? url.substring(0, url.indexOf('#')) : url;
    final queryIndex = body.indexOf('?');
    final path = queryIndex >= 0 ? body.substring(0, queryIndex) : body;
    final query = queryIndex >= 0 ? body.substring(queryIndex + 1) : '';
    final params = [
      for (final part in query.split('&'))
        if (part.isNotEmpty &&
            !part.startsWith('w=') &&
            !part.startsWith('h=') &&
            !part.startsWith('trade_key='))
          part,
    ];
    params.addAll(['w=120', 'h=120', 'trade_key=123pan-thumbnail']);
    return FileThumbnail(url: '$path?${params.join('&')}$fragment');
  }

  (String, String, String) _decodeToken(String token) {
    final parts = token.split('|');
    return (
      parts.isNotEmpty ? parts[0] : '',
      parts.length > 1 ? parts[1] : '',
      parts.length > 2 ? parts[2] : '',
    );
  }

  String? _decodeDownloadUrl(String raw) {
    final value = raw.trim();
    if (!value.contains('://')) {
      try {
        final decoded = utf8.decode(base64.decode(base64.normalize(value)));
        return decoded.startsWith('http') ? decoded : null;
      } catch (_) {
        return null;
      }
    }
    final index = value.indexOf('params=');
    if (index < 0) return null;
    var params = value.substring(index + 7).split('&').first;
    params = params.replaceAll('-', '+').replaceAll('_', '/');
    try {
      return utf8.decode(base64.decode(base64.normalize(params)));
    } catch (_) {
      return null;
    }
  }

  Future<String> _followRedirectUrl(String initial) async {
    var url = initial;
    for (var i = 0; i < 5; i++) {
      final next = await _probeRedirect(url);
      if (next == null) return url;
      url = next;
    }
    return url;
  }

  Future<String?> _probeRedirect(String url) async {
    Response<ResponseBody>? response;
    StreamSubscription<List<int>>? subscription;
    try {
      response = await _dio.getUri<ResponseBody>(
        Uri.parse(url),
        options: Options(
          headers: {'Referer': downloadReferer, 'User-Agent': dartUserAgent},
          validateStatus: (_) => true,
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      final body = response.data;
      if (body == null) return null;
      final length = int.tryParse(
        response.headers.value('content-length') ?? '',
      );
      // 大响应说明这已经是真实文件流，绝不能再把整个文件读进内存。
      if (length != null && length > 8192) {
        await body.stream.listen(null).cancel();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      final completer = Completer<void>();
      subscription = body.stream.listen(
        (chunk) {
          builder.add(chunk);
          if (builder.length > 8192) {
            subscription?.cancel();
            if (!completer.isCompleted) completer.complete();
          }
        },
        onError: (Object error, StackTrace stack) {
          if (!completer.isCompleted) completer.completeError(error, stack);
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );
      await completer.future.timeout(
        const Duration(seconds: 12),
        onTimeout: () => subscription?.cancel(),
      );
      if (builder.length > 8192) return null;
      final text = utf8
          .decode(builder.takeBytes(), allowMalformed: true)
          .trimLeft();
      if (!text.startsWith('{')) return null;
      final json = jsonDecode(text);
      if (json is! Map<String, dynamic>) return null;
      final data = json['data'];
      if (data is! Map<String, dynamic>) return null;
      final next = '${data['redirect_url'] ?? ''}';
      return next.isEmpty ? null : next;
    } catch (_) {
      return null;
    } finally {
      await subscription?.cancel();
    }
  }

  Future<Map<String, dynamic>> _getAuth(
    String url,
    String path,
    String token,
  ) async {
    final (authKey, authValue) = makeSign(path);
    final response = await _dio.getUri(
      Uri.parse(url),
      options: Options(
        headers: {
          'platform': 'web',
          'app-version': '3',
          'authorization': 'Bearer $token',
          'loginuuid': loginUuid,
          'auth-key': authKey,
          'auth-value': authValue,
          'User-Agent': webUserAgent,
          'Accept': 'application/json, text/plain, */*',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> _postAuth(
    String url,
    String path,
    Map<String, dynamic> body,
    String token, {
    String platform = 'web',
    String appVersion = '3',
  }) async {
    final (authKey, authValue) = makeSign(path);
    final response = await _dio.postUri(
      Uri.parse(url),
      data: jsonEncode(body),
      options: Options(
        headers: {
          'platform': platform,
          'app-version': appVersion,
          'authorization': 'Bearer $token',
          'loginuuid': loginUuid,
          'auth-key': authKey,
          'auth-value': authValue,
          'Content-Type': 'application/json;charset=UTF-8',
          'User-Agent': webUserAgent,
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    return _decode(response);
  }

  Map<String, dynamic> _decode(Response<dynamic> response) {
    final raw = response.data;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is String && raw.isNotEmpty) {
      try {
        final json = jsonDecode(raw);
        if (json is Map<String, dynamic>) return json;
      } catch (_) {
        // 落到下面
      }
    }
    throw Pan123Exception('响应解析失败（HTTP ${response.statusCode}）');
  }

  void _checkOk(Map<String, dynamic> json, String fallback) {
    final code = _int(json['code']);
    if (code == 0) return;
    final message = '${json['message'] ?? ''}'.trim();
    throw Pan123Exception(
      '${message.isEmpty ? fallback : message}（code $code）',
      code,
    );
  }

  static String _firstNonEmpty(List<String> values) {
    for (final value in values) {
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }
}

/// 123 云盘接口异常。
class Pan123Exception implements Exception {
  const Pan123Exception(this.message, [this.code]);

  final String message;
  final int? code;

  @override
  String toString() => message;
}
