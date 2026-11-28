/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import '../upload/upload_http.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'aes_ecb.dart';
import 'quark_models.dart';
import 'http_client.dart';

/// 蓝奏云优享版接口异常（文案与 Android 版 `strings_err_api2.xml` 一致）。
class ILanzouException implements Exception {
  const ILanzouException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 登录后能拿到的账号信息。
class ILanzouAccountInfo {
  const ILanzouAccountInfo({
    required this.userId,
    required this.account,
    required this.nickname,
  });

  final String userId;
  final String account;
  final String nickname;
}

/// 蓝奏云优享版 API（严格对齐 Android 版 `ILanzouApi`）。
///
/// 认证参数 `appToken` + `uuid` 走 URL query；`timestamp` 是
/// `AES/ECB/PKCS5Padding` 加密后的毫秒时间戳；`appToken` 特殊编码把 `%3A` 还原成冒号。
class ILanzouApi {
  ILanzouApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;

  static const String apiBase = 'https://apis.ilanzou.com';
  static const String webSite = 'https://www.ilanzou.com';
  static const String webUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const String devType = '6';
  static const String devModel = 'chrome';
  static const String devVersion = '125';
  static const String aesKey = 'lanZouY-disk-app';

  static const String getUuidPath = '$apiBase/unproved/getUuid';
  static const String loginPath = '$apiBase/unproved/login';
  static const String accountMapPath = '$apiBase/proved/user/account/map';
  static const String fileListPath = '$apiBase/proved/record/file/list';
  static const String folderSavePath = '$apiBase/proved/file/folder/save';
  static const String folderEditPath = '$apiBase/proved/file/folder/edit';
  static const String fileEditPath = '$apiBase/proved/file/edit';
  static const String folderMovePath = '$apiBase/proved/file/folder/move';
  static const String fileDeletePath = '$apiBase/proved/file/delete';
  static const String fileRedirectPath = '$apiBase/unproved/file/redirect';
  static const String shareApiBase = 'https://apix.ilanzou.com';
  static const String uploadTokenPath = '$apiBase/proved/7n/getUpToken';
  static const String uploadResultPath = '$apiBase/unproved/7n/results';
  static const String qiniuUpload = 'https://upload.qiniup.com';
  static const String qiniuBucket = 'wpanstore-lanzou';
  static const int uploadPartSize = 8 * 1024 * 1024;
  static const String shareListPath = '$shareApiBase/unproved/share/list';
  static const String shareRedirectPath =
      '$shareApiBase/unproved/file/redirect';
  static const String fileTransferPath = '$apiBase/proved/file/transfer';
  static const String fileTransferNumPath = '$apiBase/proved/file/transfer/num';
  static const String rootFolderId = '0';
  static const String folderPrefix = 'd:';
  static const String filePrefix = 'f:';

  static final RegExp _uuidPattern = RegExp(r'^[A-Za-z0-9_-]{8,128}$');
  static final RegExp _tokenPattern = RegExp(r'^[A-Za-z0-9._~+/=:!%&?\-]+$');

  Map<String, String> _commonHeaders({bool json = false}) => {
    'User-Agent': webUa,
    'Origin': webSite,
    'Referer': '$webSite/',
    'Accept': 'application/json, text/plain, */*',
    'Accept-Language': 'zh-CN,zh;q=0.9',
    // 该站 CDN/WAF（ESA + acw_tc）会对浏览器式请求放行、对「裸」HTTP 客户端返回空列表
    'sec-ch-ua':
        '"Google Chrome";v="131", "Chromium";v="131", "Not_A Brand";v="24"',
    'sec-ch-ua-mobile': '?0',
    'sec-ch-ua-platform': '"Windows"',
    'sec-fetch-dest': 'empty',
    'sec-fetch-mode': 'cors',
    'sec-fetch-site': 'same-site',
    if (json) 'Content-Type': 'application/json; charset=utf-8',
  };

  String _encodeToken(String value) {
    // Java URLEncoder 把 %3A 保留成 %3A，随后被替换回字面冒号
    return Uri.encodeQueryComponent(value).replaceAll('%3A', ':');
  }

  String _buildUrl({
    required String path,
    required String uuid,
    String? appToken,
    bool extra = true,
    List<(String, String)> params = const [],
    String? timestamp,
  }) {
    final parts = <(String, String)>[
      ('uuid', uuid),
      ('devType', devType),
      ('devCode', uuid),
      ('devModel', devModel),
      ('devVersion', devVersion),
      ('appVersion', ''),
      ('timestamp', timestamp ?? _timestamp()),
      if (appToken != null && appToken.isNotEmpty) ('appToken', appToken),
      if (extra) ('extra', '2'),
      ...params,
    ];
    final query = parts
        .map((entry) => '${entry.$1}=${_encodeToken(entry.$2)}')
        .join('&');
    return '$path?$query';
  }

  String _timestamp() => AesEcb.encryptHex(
    DateTime.now().millisecondsSinceEpoch.toString(),
    aesKey,
  );

  /// 获取设备标识：首次登录时生成，之后随账号一起持久化。
  Future<String> getUuid() async {
    final url = _buildUrl(path: getUuidPath, uuid: '');
    final json = await _exec(url);
    final uuid = _str(json['uuid']);
    if (!_uuidPattern.hasMatch(uuid)) {
      throw const ILanzouException('蓝奏优享未返回有效设备标识');
    }
    return uuid;
  }

  /// 账号密码登录，返回 appToken。
  Future<String> login({
    required String account,
    required String password,
    required String uuid,
  }) async {
    final name = account.trim();
    if (name.isEmpty || password.isEmpty) {
      throw const ILanzouException('请输入蓝奏优享账号和密码');
    }
    if (name.length > 254) {
      throw const ILanzouException('蓝奏优享用户名过长');
    }
    if (password.length > 256) {
      throw const ILanzouException('蓝奏优享密码过长');
    }
    final url = _buildUrl(path: loginPath, uuid: uuid);
    final json = await _execLogin(url, {
      'loginName': name,
      'loginPwd': password,
    });
    final data = json['data'];
    final token = data is Map ? _str(data['appToken']) : '';
    if (token.length < 16 || !_tokenPattern.hasMatch(token)) {
      throw const ILanzouException('蓝奏优享未返回登录凭据，请切换网页登录');
    }
    return token;
  }

  /// 账号信息（失败返回 null，不影响登录本身）。
  Future<ILanzouAccountInfo?> fetchAccountInfo(
    String appToken,
    String uuid,
  ) async {
    try {
      final url = _buildUrl(
        path: accountMapPath,
        uuid: uuid,
        appToken: appToken,
      );
      final json = await _exec(url);
      final map = json['map'];
      if (map is! Map) return null;
      var userId = _str(map['userId']);
      if (userId.isEmpty) {
        final numeric = map['userId'];
        if (numeric is num && numeric != 0) userId = '$numeric';
      }
      if (userId.isEmpty) return null;
      final nickname = _firstNonBlank([
        _str(map['nickName']),
        _str(map['nickname']),
        _str(map['account']),
      ]);
      return ILanzouAccountInfo(
        userId: userId,
        account: _str(map['account']),
        nickname: nickname.isEmpty ? '蓝奏优享用户' : nickname,
      );
    } catch (_) {
      return null;
    }
  }

  /// 该接口的 fileSize 单位是 KiB，向上取整且最小 1。
  static int uploadSizeKiB(int size) => max(1, (size + 1023) ~/ 1024);

  /// 上传文件（对齐 Android `ILanzouApi.upload`）。
  ///
  /// 预请求登记 MD5 换七牛 upToken（`-1` 为秒传命中）；小文件走表单上传，
  /// 大文件按 8 MiB 分段直传后合并；最后轮询结果拿 fileId。
  /// 返回的 fileId 带 `f:` 前缀。
  Future<String> upload({
    required UploadIo io,
    required UploadSource file,
    required String folderId,
    required String appToken,
    required String uuid,
  }) async {
    io.progress(UploadPhase.preparing, 0);
    final md5 = await io.digest('MD5');
    final preUrl = _buildUrl(
      path: uploadTokenPath,
      uuid: uuid,
      appToken: appToken,
    );
    final pre = _uploadJson(
      await _uploadSendBytes(
        io: io,
        method: 'POST',
        url: preUrl,
        headers: _commonHeaders(json: true),
        body: jsonEncode({
          'fileId': '',
          'fileName': file.name,
          'fileSize': uploadSizeKiB(file.size),
          'folderId': folderId.trim().isEmpty ? rootFolderId : folderId,
          'md5': md5,
          'type': 1,
        }),
      ),
    );
    final upToken = _str(pre['upToken']);
    if (upToken.isEmpty) {
      throw const UploadException('蓝奏优享未返回上传授权');
    }
    if (upToken == '-1') {
      final map = pre['map'];
      final id = map is Map ? _str(map['fileId']) : '';
      if (id.isEmpty) {
        throw const UploadException('蓝奏优享未确认秒传文件');
      }
      io.progress(UploadPhase.finishing, file.size);
      return '$filePrefix$id';
    }

    final account = (await fetchAccountInfo(appToken, uuid))?.account ?? '';
    if (account.trim().isEmpty) {
      throw const UploadException('蓝奏优享未返回上传账号信息，请重新登录后再试');
    }
    final now = DateTime.now();
    final key =
        'disk/${now.year}/'
        '${now.month.toString().padLeft(2, '0')}/'
        '${now.day.toString().padLeft(2, '0')}/$account/'
        '${now.millisecondsSinceEpoch}.rar';
    const headers = <String, String>{
      'User-Agent': webUa,
      'Origin': webSite,
      'Referer': '$webSite/',
    };

    String token;
    if (file.size <= uploadPartSize) {
      final boundary = UploadMultipart.boundary();
      final fields = <String, String>{
        'token': upToken,
        'key': key,
        'fname': file.name,
      };
      final formIo = _multipartIo(io);
      final formFile = formIo.source;
      final total = UploadMultipart.length(
        boundary: boundary,
        fields: fields,
        file: formFile,
        fileField: 'file',
      );
      final openLength = _multipartOpenLength(
        boundary: boundary,
        fields: fields,
        file: formFile,
        fileField: 'file',
      );
      final response = await const UploadHttp().send(
        method: 'POST',
        url: qiniuUpload,
        headers: {
          ...headers,
          'Content-Type': 'multipart/form-data; boundary=$boundary',
        },
        body: UploadMultipart.stream(
          boundary: boundary,
          fields: fields,
          io: formIo,
          fileField: 'file',
        ),
        contentLength: total,
        cancelToken: io.cancelToken,
        onSent: (sent) => io.progress(
          UploadPhase.uploading,
          max(0, min(file.size, sent - openLength)),
        ),
      );
      io.progress(UploadPhase.uploading, file.size);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw UploadException('文件上传失败（HTTP ${response.statusCode}）');
      }
      token = _str(_tryJson(response.text)?['token']);
    } else {
      final auth = <String, String>{
        ...headers,
        'Authorization': 'UpToken $upToken',
      };
      final objectKey = base64Url.encode(utf8.encode(key));
      final base =
          '$qiniuUpload/buckets/$qiniuBucket/objects/'
          '$objectKey/uploads';
      final init = await _uploadSendBytes(
        io: io,
        method: 'POST',
        url: base,
        headers: auth,
        contentType: 'application/octet-stream',
      );
      if (init.statusCode < 200 || init.statusCode >= 300) {
        throw const UploadException('蓝奏优享无法创建分段上传');
      }
      final uploadId = _str(_tryJson(init.text)?['uploadId']);
      if (uploadId.isEmpty) {
        throw const UploadException('蓝奏优享未返回分段上传标识');
      }
      final parts = <Map<String, dynamic>>[];
      var offset = 0;
      while (offset < file.size) {
        final stop = min(file.size, offset + uploadPartSize);
        final number = parts.length + 1;
        final part = await _uploadPart(
          io: io,
          file: file,
          url: '$base/$uploadId/$number',
          headers: auth,
          start: offset,
          end: stop,
        );
        if (part.statusCode < 200 || part.statusCode >= 300) {
          throw UploadException('文件上传失败（HTTP ${part.statusCode}）');
        }
        final etag = _str(_tryJson(part.text)?['etag']);
        if (etag.isEmpty) {
          throw const UploadException('蓝奏优享未确认上传分段');
        }
        parts.add({'partNumber': number, 'etag': etag});
        offset = stop;
      }
      io.progress(UploadPhase.finishing, file.size);
      final commit = await _uploadSendBytes(
        io: io,
        method: 'POST',
        url: '$base/$uploadId',
        headers: auth,
        body: jsonEncode({'fname': file.name, 'parts': parts}),
        contentType: 'application/json',
      );
      if (commit.statusCode < 200 || commit.statusCode >= 300) {
        throw const UploadException('蓝奏优享无法合并上传分段');
      }
      token = _str(_tryJson(commit.text)?['token']);
    }
    if (token.isEmpty) {
      throw const UploadException('蓝奏优享未返回上传结果');
    }
    io.progress(UploadPhase.finishing, file.size);
    for (var poll = 0; poll < 30; poll++) {
      io.cancelToken.throwIfCancelled();
      final url = _buildUrl(
        path: uploadResultPath,
        uuid: uuid,
        appToken: null,
        extra: true,
        params: [('tokenList', token), ('tokenTime', _uploadTokenTime())],
      );
      final result = _uploadJson(
        await _uploadSendBytes(
          io: io,
          method: 'POST',
          url: url,
          headers: _commonHeaders(),
        ),
      );
      final list = result['list'];
      if (list is List && list.isNotEmpty && list.first is Map) {
        final first = Map<String, dynamic>.from(list.first as Map);
        if (_uploadInt(first['status'], 0) == 1) {
          final id = _str(first['fileId']);
          if (id.isEmpty) {
            throw const UploadException('蓝奏优享未确认上传文件标识');
          }
          return '$filePrefix$id';
        }
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw const UploadException('蓝奏优享仍在处理上传，请稍后刷新列表');
  }

  Future<UploadHttpResponse> _uploadSendBytes({
    required UploadIo io,
    required String method,
    required String url,
    required Map<String, String> headers,
    String body = '',
    String? contentType,
  }) {
    final payload = utf8.encode(body);
    final requestHeaders = <String, String>{...headers};
    if (contentType != null) {
      requestHeaders['Content-Type'] = contentType;
    }
    return const UploadHttp().send(
      method: method,
      url: url,
      headers: requestHeaders,
      body: Stream<List<int>>.value(payload),
      contentLength: payload.length,
      cancelToken: io.cancelToken,
    );
  }

  Future<UploadHttpResponse> _uploadPart({
    required UploadIo io,
    required UploadSource file,
    required String url,
    required Map<String, String> headers,
    required int start,
    required int end,
  }) async {
    var attempt = 0;
    while (true) {
      io.cancelToken.throwIfCancelled();
      try {
        return await const UploadHttp().send(
          method: 'PUT',
          url: url,
          headers: {...headers, 'Content-Type': file.mimeType},
          body: io.open(start: start, end: end),
          contentLength: end - start,
          cancelToken: io.cancelToken,
          onSent: (sent) => io.progress(UploadPhase.uploading, start + sent),
        );
      } on UploadException catch (error) {
        if (error.cancelled || io.cancelToken.isCancelled) rethrow;
        final retryable =
            error.message.startsWith('网络错误：') ||
            error.message.startsWith('上传请求失败：') ||
            error.message == '上传响应超时';
        if (attempt >= 1 || !retryable) rethrow;
        attempt++;
        await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
      }
    }
  }

  Map<String, dynamic> _uploadJson(UploadHttpResponse response) {
    final status = response.statusCode;
    if (status < 200 || status >= 300) {
      if (status == 401 || status == 403) {
        throw const UploadException('蓝奏优享登录已过期，请重新登录');
      }
      throw UploadException('蓝奏优享请求失败（$status），请检查登录信息或稍后重试');
    }
    final json = _tryJson(response.text);
    if (json == null) {
      throw UploadException('蓝奏优享请求失败（$status），请检查登录信息或稍后重试');
    }
    final code = _int(json['code']);
    if (code != 200) {
      if (code == -1 || code == -2) {
        throw const UploadException('蓝奏优享登录已过期，请重新登录');
      }
      throw UploadException('蓝奏优享请求失败（$code），请检查登录信息或稍后重试');
    }
    return json;
  }

  static UploadIo _multipartIo(UploadIo io) {
    final name = io.source.name.replaceAll('"', '');
    if (name == io.source.name) return io;
    return UploadIo(
      source: UploadSource(
        path: io.source.path,
        name: name,
        size: io.source.size,
        mimeType: io.source.mimeType,
      ),
      cancelToken: io.cancelToken,
      onProgress: io.onProgress,
    );
  }

  static int _multipartOpenLength({
    required String boundary,
    required Map<String, String> fields,
    required UploadSource file,
    required String fileField,
  }) {
    final empty = UploadMultipart.length(
      boundary: boundary,
      fields: fields,
      file: UploadSource(
        path: file.path,
        name: file.name,
        size: 0,
        mimeType: file.mimeType,
      ),
      fileField: fileField,
    );
    return empty - (boundary.length + 8);
  }

  static String _uploadTokenTime() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}T'
        '${two(now.hour)}:${two(now.minute)}:${two(now.second)}.'
        '${now.millisecond.toString().padLeft(3, '0')}';
  }

  static int _uploadInt(Object? value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? fallback;
  }

  // ---------------------------------------------------------------- 分享与个人盘

  String _shareUrl({
    required String path,
    required String uuid,
    required String shareId,
    required List<(String, String)> params,
  }) {
    final parts = <(String, String)>[
      ('uuid', uuid),
      ('devType', devType),
      ('devCode', uuid),
      ('devModel', 'Chrome'),
      ('devVersion', devVersion),
      ('appVersion', ''),
      ('timestamp', _timestamp()),
      ('extra', '2'),
      ('shareId', shareId),
      ...params,
    ];
    final query = parts
        .map((entry) => '${entry.$1}=${_encodeToken(entry.$2)}')
        .join('&');
    return '$path?$query';
  }

  Future<Map<String, dynamic>> _execPost(
    String url,
    Map<String, dynamic> body,
  ) async {
    final response = await _request(
      () => _dio.postUri<dynamic>(
        Uri.parse(url),
        data: jsonEncode(body),
        options: Options(
          headers: _commonHeaders(json: true),
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      ),
    );
    final status = response.statusCode ?? 0;
    final contentType = response.headers.value('content-type') ?? '';
    final json = _tryJson(_text(response.data));
    if (status < 200 || status >= 300) {
      if (status == 401 || status == 403) {
        throw const ILanzouException('蓝奏优享登录已过期，请重新登录');
      }
      if (status == 409 && contentType.contains('text/html')) {
        throw const ILanzouException('蓝奏优享的访问验证未通过，请稍后重试或使用网页登录');
      }
      throw ILanzouException('蓝奏优享请求失败（$status）');
    }
    if (json == null) {
      if (contentType.contains('text/html')) {
        throw const ILanzouException('蓝奏优享的访问验证未通过，请稍后重试或使用网页登录');
      }
      throw ILanzouException('蓝奏优享请求失败（$status）');
    }
    final code = _int(json['code']);
    if (code != 200) {
      if (code == -1 || code == -2) {
        throw const ILanzouException('蓝奏优享登录已过期，请重新登录');
      }
      final message = _str(json['msg']);
      throw ILanzouException(
        message.isEmpty ? '蓝奏优享请求失败（${json['code']}）' : message,
      );
    }
    return json;
  }

  Future<Map<String, dynamic>> _execShare(String url) async {
    final response = await _request(
      () => _dio.getUri<dynamic>(
        Uri.parse(url),
        options: Options(
          headers: _commonHeaders(),
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      ),
    );
    final status = response.statusCode ?? 0;
    final json = _tryJson(_text(response.data));
    if (json == null) {
      throw ILanzouException('蓝奏优享分享请求失败（$status）');
    }
    if (_int(json['code']) != 200) {
      final message = _str(json['msg']);
      throw ILanzouException(
        message.isEmpty ? '蓝奏优享分享请求失败（${json['code']}）' : message,
      );
    }
    return json;
  }

  Future<DownloadLink> _redirectLink(String url, String apiOrigin) async {
    final response = await _request(
      () => _dio.getUri<dynamic>(
        Uri.parse(url),
        options: Options(
          headers: _commonHeaders(),
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
          followRedirects: false,
        ),
      ),
    );
    final status = response.statusCode ?? 0;
    final location = response.headers.value('location');
    if (status >= 300 &&
        status < 400 &&
        location != null &&
        location.isNotEmpty) {
      final resolved = Uri.tryParse(location)?.hasScheme == true
          ? location
          : Uri.parse(apiOrigin).resolve(location).toString();
      return DownloadLink(
        fid: '',
        fileName: '',
        url: resolved,
        size: 0,
        cookie: '',
      );
    }
    final json = _tryJson(_text(response.data));
    if (json == null) {
      throw const ILanzouException('蓝奏优享未返回下载地址');
    }
    final link = _firstNonBlank([
      _str(json['url']),
      _str((json['data'] is Map ? (json['data'] as Map)['url'] : '')),
    ]);
    if (link.isEmpty) {
      final message = _str(json['msg']);
      throw ILanzouException(message.isEmpty ? '蓝奏优享未返回下载地址或没有下载权限' : message);
    }
    return DownloadLink(fid: '', fileName: '', url: link, size: 0, cookie: '');
  }

  /// 个人盘文件列表（自动翻页）。
  Future<List<ShareFile>> listFiles({
    required String appToken,
    required String uuid,
    required String folderId,
  }) async {
    final all = <ShareFile>[];
    final seen = <String>{};
    var page = 1;
    while (page <= 1000) {
      final url = _buildUrl(
        path: fileListPath,
        uuid: uuid,
        appToken: appToken,
        extra: true,
        params: [
          ('offset', '$page'),
          ('limit', '60'),
          ('folderId', folderId),
          ('type', '0'),
        ],
      );
      final json = await _exec(url);
      final list = json['list'];
      if (list is! List || list.isEmpty) break;
      var added = 0;
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final file = _parseItem(item);
        if (file != null && seen.add(file.fid)) {
          all.add(file);
          added++;
        }
      }
      if (added == 0) throw const ILanzouException('蓝奏优享文件分页异常');
      final totalPage = _int(json['totalPage']);
      if (totalPage > 0 && page >= totalPage) break;
      if (totalPage <= 0 && list.length < 60) break;
      page++;
    }
    return all;
  }

  ShareFile? _parseItem(Map<String, dynamic> item) {
    if (_int(item['fileType']) == 2) {
      final id = _firstNonBlank([
        _str(item['folderId']),
        '${_int(item['folderId'])}',
      ]);
      if (id.isEmpty || id == '0') return null;
      return ShareFile(
        fid: '$folderPrefix$id',
        name: _str(item['folderName']),
        size: 0,
        isDir: true,
        fidToken: '',
        updatedAt: _firstNonBlank([
          _str(item['updTime']),
          _str(item['addTime']),
        ]),
        parentFid: '$folderPrefix${_str(item['folderId'])}',
      );
    }
    final id = _firstNonBlank([
      _str(item['fileId']),
      '${_int(item['fileId'])}',
    ]);
    if (id.isEmpty || id == '0') return null;
    return ShareFile(
      fid: '$filePrefix$id',
      name: _str(item['fileName']),
      size: _int(item['fileSize']) * 1024,
      isDir: false,
      fidToken: '',
      updatedAt: _firstNonBlank([_str(item['updTime']), _str(item['addTime'])]),
      parentFid: '$folderPrefix${_str(item['folderId'])}',
    );
  }

  Future<QuotaInfo> getQuota({
    required String appToken,
    required String uuid,
  }) async {
    final url = _buildUrl(
      path: accountMapPath,
      uuid: uuid,
      appToken: appToken,
      extra: true,
    );
    final json = await _exec(url);
    final map = json['map'];
    if (map is! Map) throw const ILanzouException('蓝奏优享未返回容量信息');
    final used = _int(map['usedSize']) * 1024;
    final total =
        (_int(map['totalSize']) +
            _int(map['vipSize']) +
            _int(map['rewardSize'])) *
        1024;
    return QuotaInfo(used: used, total: total);
  }

  Future<String> createDir({
    required String appToken,
    required String uuid,
    required String parentId,
    required String name,
  }) async {
    final url = _buildUrl(
      path: folderSavePath,
      uuid: uuid,
      appToken: appToken,
      extra: true,
    );
    final json = await _execPost(url, {
      'folderDesc': '',
      'folderId': parentId.isEmpty ? rootFolderId : parentId,
      'folderName': name,
    });
    final list = json['list'];
    final first = list is List && list.isNotEmpty ? list.first : null;
    final id = first is Map
        ? _firstNonBlank([_str(first['id']), '${_int(first['id'])}'])
        : '';
    if (id.isEmpty || id == '0') {
      throw const ILanzouException('蓝奏优享未返回新文件夹信息');
    }
    return id;
  }

  Future<void> renameFolder({
    required String appToken,
    required String uuid,
    required String folderId,
    required String newName,
  }) async {
    final url = _buildUrl(
      path: folderEditPath,
      uuid: uuid,
      appToken: appToken,
      extra: true,
    );
    await _execPost(url, {
      'folderDesc': '',
      'folderId': folderId,
      'folderName': newName,
    });
  }

  Future<void> renameFile({
    required String appToken,
    required String uuid,
    required String fileId,
    required String newName,
  }) async {
    final url = _buildUrl(
      path: fileEditPath,
      uuid: uuid,
      appToken: appToken,
      extra: true,
    );
    await _execPost(url, {
      'fileDesc': '',
      'fileId': fileId,
      'fileName': newName,
    });
  }

  Future<void> moveEntries({
    required String appToken,
    required String uuid,
    required List<String> folderIds,
    required List<String> fileIds,
    required String targetId,
  }) async {
    final url = _buildUrl(
      path: folderMovePath,
      uuid: uuid,
      appToken: appToken,
      extra: true,
    );
    await _execPost(url, {
      'folderIds': folderIds.join(','),
      'fileIds': fileIds.join(','),
      'targetId': targetId.isEmpty ? rootFolderId : targetId,
    });
  }

  Future<void> deleteEntries({
    required String appToken,
    required String uuid,
    required List<String> folderIds,
    required List<String> fileIds,
  }) async {
    final url = _buildUrl(
      path: fileDeletePath,
      uuid: uuid,
      appToken: appToken,
      extra: true,
    );
    await _execPost(url, {
      'folderIds': folderIds.join(','),
      'fileIds': fileIds.join(','),
      'status': 0,
    });
  }

  Future<DownloadLink> getDownloadLink({
    required String appToken,
    required String uuid,
    required String fileId,
    required String userId,
  }) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final encTs = AesEcb.encryptHex('$ts', aesKey);
    final url = _buildUrl(
      path: fileRedirectPath,
      uuid: uuid,
      appToken: appToken,
      extra: false,
      timestamp: encTs,
      params: [
        ('enable', '1'),
        ('downloadId', AesEcb.encryptHex('$fileId|$userId', aesKey)),
        ('auth', AesEcb.encryptHex('$fileId|$ts', aesKey)),
        ('timestamp', encTs),
      ],
    );
    return _redirectLink(url, apiBase);
  }

  /// 分享列表（匿名可用）。
  Future<List<ShareFile>> shareList({
    required String shareId,
    required String? folderId,
    required String uuid,
  }) async {
    final all = <ShareFile>[];
    final seen = <String>{};
    var page = 1;
    while (page <= 1000) {
      final params = <(String, String)>[
        if (folderId != null && folderId.isNotEmpty) ('folderId', folderId),
        ('offset', '$page'),
        ('limit', '60'),
      ];
      final url = _shareUrl(
        path: shareListPath,
        uuid: uuid,
        shareId: shareId,
        params: params,
      );
      final json = await _execShare(url);
      final list = json['list'];
      if (list is! List || list.isEmpty) break;
      var added = 0;
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final file = _parseItem(item);
        if (file != null && seen.add(file.fid)) {
          all.add(file);
          added++;
        }
      }
      if (added == 0) break;
      final totalPage = _int(json['totalPage']);
      if (totalPage > 0 && page >= totalPage) break;
      if (totalPage <= 0 && list.length < 60) break;
      page++;
    }
    return all;
  }

  Future<DownloadLink> shareDownload({
    required String shareId,
    required String fileId,
    required String userId,
    required String uuid,
  }) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final params = <(String, String)>[
      ('downloadId', AesEcb.encryptHex('$fileId|$userId', aesKey)),
      ('enable', '1'),
      ('devType', devType),
      ('uuid', uuid),
      ('timestamp', AesEcb.encryptHex('$ts', aesKey)),
      ('auth', AesEcb.encryptHex('$fileId|$ts', aesKey)),
      ('shareId', shareId),
    ];
    final query = params
        .map((entry) => '${entry.$1}=${_encodeToken(entry.$2)}')
        .join('&');
    return _redirectLink('$shareRedirectPath?$query', shareApiBase);
  }

  Future<String> transferShare({
    required String appToken,
    required String uuid,
    required String shareId,
    required List<String> fileIds,
    required List<String> folderIds,
    required String targetFolderId,
  }) async {
    final url = _buildUrl(
      path: fileTransferPath,
      uuid: uuid,
      appToken: appToken,
      extra: true,
    );
    final json = await _execPost(url, {
      'targetFileId': fileIds.join(','),
      'targetFolderId': folderIds.join(','),
      'folderId': targetFolderId.isEmpty ? rootFolderId : targetFolderId,
      'shareId': shareId,
    });
    final data = json['data'];
    final map = json['map'];
    return _firstNonBlank([
      data is Map ? _str(data['transferKey']) : '',
      map is Map ? _str(map['transferKey']) : '',
      _str(json['transferKey']),
      _str(json['data']),
    ]);
  }

  Future<int> transferCount({
    required String appToken,
    required String uuid,
    required String transferKey,
  }) async {
    final url = _buildUrl(
      path: fileTransferNumPath,
      uuid: uuid,
      appToken: appToken,
      extra: true,
      params: [('transferKey', transferKey)],
    );
    final json = await _exec(url);
    final map = json['map'];
    return map is Map ? _int(map['num']) : 0;
  }

  void dispose() => _dio.close(force: true);

  /// 执行请求并校验业务码；409 + text/html 访问验证自动重试一次。
  Future<Map<String, dynamic>> _exec(String url) async {
    try {
      return await _doExec(url);
    } on _AccessChallenge {
      try {
        return await _doExec(url);
      } on _AccessChallenge {
        throw const ILanzouException('蓝奏优享的访问验证未通过，请稍后重试或使用网页登录');
      }
    }
  }

  /// 登录专用执行：code -1/-2 统一报「登录已过期」对登录不合适，
  /// 登录失败（如「用户账号不存在」「密码错误」）要原样透出服务端 msg。
  Future<Map<String, dynamic>> _execLogin(
    String url,
    Map<String, dynamic> body,
  ) async {
    try {
      return await _doExecLogin(url, body);
    } on _AccessChallenge {
      try {
        return await _doExecLogin(url, body);
      } on _AccessChallenge {
        throw const ILanzouException('蓝奏优享的访问验证未通过，请稍后重试');
      }
    }
  }

  Future<Map<String, dynamic>> _doExecLogin(
    String url,
    Map<String, dynamic> body,
  ) async {
    final response = await _request(
      () => _dio.postUri<dynamic>(
        Uri.parse(url),
        data: jsonEncode(body),
        options: Options(
          headers: _commonHeaders(json: true),
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      ),
    );
    final status = response.statusCode ?? 0;
    final contentType = response.headers.value('content-type') ?? '';
    final raw = _text(response.data);
    final json = _tryJson(raw);

    if (status < 200 || status >= 300) {
      if (status == 409 && contentType.contains('text/html')) {
        throw _AccessChallenge();
      }
      throw ILanzouException('蓝奏优享请求失败（$status）');
    }
    if (json == null) {
      if (contentType.contains('text/html')) throw _AccessChallenge();
      throw ILanzouException('蓝奏优享请求失败（$status）');
    }
    if (_int(json['code']) != 200) {
      final message = _str(json['msg']);
      throw ILanzouException(message.isEmpty ? '蓝奏优享登录失败，请检查账号密码' : message);
    }
    return json;
  }

  Future<Map<String, dynamic>> _doExec(String url) async {
    final response = await _request(
      () => _dio.getUri<dynamic>(
        Uri.parse(url),
        options: Options(
          headers: _commonHeaders(),
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      ),
    );
    final status = response.statusCode ?? 0;
    final contentType = response.headers.value('content-type') ?? '';
    final json = _tryJson(_text(response.data));

    if (status < 200 || status >= 300) {
      if (status == 401 || status == 403) {
        throw const ILanzouException('蓝奏优享登录已过期，请重新登录');
      }
      if (status == 409 && contentType.contains('text/html')) {
        throw _AccessChallenge();
      }
      throw ILanzouException('蓝奏优享请求失败（$status），请检查登录信息或稍后重试');
    }
    if (json == null) {
      if (contentType.contains('text/html')) throw _AccessChallenge();
      throw ILanzouException('蓝奏优享请求失败（$status），请检查登录信息或稍后重试');
    }
    final code = _int(json['code']);
    if (code != 200) {
      if (code == -1 || code == -2) {
        throw const ILanzouException('蓝奏优享登录已过期，请重新登录');
      }
      throw ILanzouException('蓝奏优享请求失败（$code），请检查登录信息或稍后重试');
    }
    return json;
  }

  Future<Response<dynamic>> _request(
    Future<Response<dynamic>> Function() send,
  ) async {
    try {
      return await send();
    } on DioException catch (error) {
      throw ILanzouException(error.message ?? '网络请求失败');
    }
  }

  static String _text(Object? data) {
    if (data is String) return data;
    if (data == null) return '';
    return jsonEncode(data);
  }

  static Map<String, dynamic>? _tryJson(String raw) {
    if (raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String _str(Object? value) => value == null ? '' : '$value'.trim();

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? -1;
  }

  static String _firstNonBlank(List<String> values) {
    for (final value in values) {
      if (value.isNotEmpty) return value;
    }
    return '';
  }
}

/// 内部信号：访问验证页
class _AccessChallenge implements Exception {
  const _AccessChallenge();
}
