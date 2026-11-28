/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:dio/dio.dart';

import '../upload/upload_http.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'http_client.dart';
import 'pan115_crypto.dart';
import 'quark_models.dart';

class Pan115SharePage {
  const Pan115SharePage({
    required this.files,
    required this.total,
    required this.userId,
    required this.title,
    required this.shareState,
  });

  final List<ShareFile> files;
  final int total;
  final String userId;
  final String title;
  final int shareState;
}

/// 115 网盘接口（Cookie 认证；个人盘 + 分享 + 电脑端下载协议）。
class Pan115Api {
  Pan115Api({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;

  static const String apiBase = 'https://webapi.115.com';
  static const String proBase = 'https://proapi.115.com';
  static const String shareHost = 'https://115cdn.com';
  static const String referer = 'https://115.com/';
  static const String downloadReferer = 'https://115.com/';
  static const String webUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/127.0.0.0 Safari/537.36';
  static const String clientUa = 'Mozilla/5.0 115Browser/36.0.1';
  static const String appId = '250528';

  static const String userInfoUrl = '$apiBase/user/info?ct=json';
  static const String filesUrl = '$apiBase/files';
  static const String indexInfoUrl =
      '$apiBase/files/index_info?count_space_nums=1';
  static const String fileAddUrl = '$apiBase/files/add';
  static const String fileMoveUrl = '$apiBase/files/move';
  static const String fileRenameUrl = '$apiBase/files/batch_rename';
  static const String fileDeleteUrl = '$apiBase/rb/delete';
  static const String fileDownloadUrl = '$apiBase/files/download';
  static const String appDownloadUrl = '$proBase/app/chrome/downurl';
  static const String shareSnapUrl = '$apiBase/share/snap';
  static const String shareDownloadUrl = '$apiBase/share/downurl';
  static const String shareReceiveUrl = '$apiBase/share/receive';
  static const String allowProtocolUrl = '$apiBase/user/allow_protocol';
  static const String shareSendUrl = '$apiBase/share/send';
  static const String shareUpdateUrl = '$apiBase/share/updateshare';
  static const String rootCid = '0';
  static const String uploadInitUrl =
      'https://uplb.115.com/3.0/sampleinitupload.php';
  static const int uploadMaxSize = 5 * 1024 * 1024 * 1024;

  // ---------- 分享 ----------

  Future<Pan115SharePage> getSharePage({
    required String shareCode,
    required String receiveCode,
    required String cid,
    required String cookie,
    int offset = 0,
  }) async {
    final uri = Uri.parse(shareSnapUrl).replace(
      queryParameters: {
        'share_code': shareCode,
        'receive_code': receiveCode,
        'offset': '$offset',
        'limit': '100',
        'asc': '0',
        'cid': cid.isEmpty ? rootCid : cid,
        'format': 'json',
      },
    );
    final (json, _) = await _getJson(
      uri.toString(),
      cookie,
      _shareReferer(shareCode, receiveCode),
    );
    _checkState(json, '获取分享文件列表失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      return const Pan115SharePage(
        files: [],
        total: 0,
        userId: '',
        title: '',
        shareState: 0,
      );
    }
    final shareInfo = data['shareinfo'];
    final userInfo = data['userinfo'];
    return Pan115SharePage(
      files: _parseShareFiles(data),
      total: _int(data['count']),
      userId: userInfo is Map ? '${userInfo['user_id'] ?? ''}' : '',
      title: shareInfo is Map ? '${shareInfo['share_title'] ?? ''}' : '',
      shareState: _int(
        data['share_state'] ??
            (shareInfo is Map ? shareInfo['share_state'] : 0),
      ),
    );
  }

  Future<DownloadLink> getShareDownloadLink({
    required String shareCode,
    required String receiveCode,
    required String userId,
    required ShareFile file,
    required String cookie,
  }) async {
    if (userId.isEmpty) throw const Pan115Exception('缺少分享者 ID');
    final uri = Uri.parse(shareDownloadUrl).replace(
      queryParameters: {
        'dl': '1',
        'user_id': userId,
        'share_code': shareCode,
        'file_id': file.fid,
        if (receiveCode.isNotEmpty) 'receive_code': receiveCode,
      },
    );
    final (json, cdnCookie) = await _getJson(
      uri.toString(),
      cookie,
      _shareReferer(shareCode, receiveCode),
      userAgent: clientUa,
    );
    _checkState(json, '获取下载直链失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const Pan115Exception('未返回下载信息');
    }
    final url = _firstNonEmpty([
      '${data['file_url_302'] ?? ''}',
      '${data['file_url'] ?? ''}',
      if (data['url'] is Map) '${(data['url'] as Map)['url'] ?? ''}',
    ]);
    if (url.isEmpty) throw const Pan115Exception('未返回下载地址');
    return DownloadLink(
      fid: file.fid,
      fileName: '${data['fn'] ?? file.name}',
      url: url,
      size: int.tryParse('${data['fs'] ?? ''}') ?? file.size,
      cookie: cdnCookie ?? '',
    );
  }

  Future<void> receiveShare({
    required String shareCode,
    required String receiveCode,
    required String fileId,
    required String toCid,
    required String cookie,
  }) async {
    final json = await _postForm(shareReceiveUrl, cookie, referer, {
      'share_code': shareCode,
      'receive_code': receiveCode,
      'file_id': fileId,
      'cid': toCid.isEmpty ? rootCid : toCid,
    });
    _checkState(json, '转存失败');
  }

  // ---------- 个人盘 ----------

  Future<List<ShareFile>> listFiles({
    required String cid,
    required String cookie,
  }) async {
    final all = <ShareFile>[];
    for (var offset = 0; offset < 100000; offset += 100) {
      final uri = Uri.parse(filesUrl).replace(
        queryParameters: {
          'aid': '1',
          'cid': cid.isEmpty ? rootCid : cid,
          'o': 'user_ptime',
          'asc': '0',
          'offset': '$offset',
          'show_dir': '1',
          'limit': '100',
          'snap': '0',
          'natsort': '1',
          'record_open_time': '1',
          'count_folders': '1',
          'format': 'json',
        },
      );
      final (json, _) = await _getJson(uri.toString(), cookie, referer);
      _checkState(json, '获取文件列表失败');
      final batch = _parsePersonalFiles(json);
      all.addAll(batch);
      final total = _int(json['count']);
      if (batch.length < 100 || (total > 0 && all.length >= total)) break;
    }
    return all;
  }

  Future<DownloadLink> getDownloadLink({
    required ShareFile file,
    required String cookie,
  }) async {
    final pickCode = file.fidToken;
    if (pickCode.isEmpty) throw const Pan115Exception('文件缺少 pickcode');
    try {
      final link = await getAppDownloadLink(pickCode: pickCode, cookie: cookie);
      return DownloadLink(
        fid: file.fid,
        fileName: link.fileName.isEmpty ? file.name : link.fileName,
        url: link.url,
        size: link.size > 0 ? link.size : file.size,
        cookie: link.cookie,
      );
    } catch (_) {
      return _getWebDownloadLink(file, pickCode, cookie);
    }
  }

  Future<DownloadLink> getAppDownloadLink({
    required String pickCode,
    required String cookie,
  }) async {
    final key = Pan115Crypto.newKey();
    final payload = jsonEncode({'pickcode': pickCode});
    final data = Pan115Crypto.encode(payload, key);
    final uri = Uri.parse(
      '$appDownloadUrl?t=${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
    );
    final (json, cdnCookie) = await _postFormWithCookie(
      uri.toString(),
      cookie,
      downloadReferer,
      {'data': data},
      userAgent: clientUa,
    );
    _checkState(json, '获取高速下载直链失败');
    final encrypted = '${json['data'] ?? ''}';
    if (encrypted.isEmpty) throw const Pan115Exception('未返回下载信息');
    final decoded = jsonDecode(Pan115Crypto.decode(encrypted, key));
    if (decoded is! Map) throw const Pan115Exception('下载响应解析失败');
    Map? info;
    for (final value in decoded.values) {
      if (value is Map && value['url'] is Map) {
        info = value.cast<String, dynamic>();
        break;
      }
    }
    if (info == null) throw const Pan115Exception('未返回下载信息');
    final url = '${(info['url'] as Map)['url'] ?? ''}';
    if (url.isEmpty) throw const Pan115Exception('未返回下载地址');
    return DownloadLink(
      fid: '${info['pick_code'] ?? pickCode}',
      fileName: '${info['file_name'] ?? ''}',
      url: url,
      size: int.tryParse('${info['file_size'] ?? ''}') ?? -1,
      cookie: cdnCookie ?? '',
    );
  }

  Future<DownloadLink> _getWebDownloadLink(
    ShareFile file,
    String pickCode,
    String cookie,
  ) async {
    final uri = Uri.parse(
      '$fileDownloadUrl?pickcode=${Uri.encodeQueryComponent(pickCode)}',
    );
    final (json, cdnCookie) = await _getJson(
      uri.toString(),
      cookie,
      downloadReferer,
      userAgent: clientUa,
    );
    _checkState(json, '获取下载直链失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const Pan115Exception('未返回下载信息');
    }
    final url = '${data['file_url'] ?? ''}';
    if (url.isEmpty) throw const Pan115Exception('未返回下载地址');
    return DownloadLink(
      fid: file.fid,
      fileName: '${data['file_name'] ?? file.name}',
      url: url,
      size: int.tryParse('${data['file_size'] ?? ''}') ?? file.size,
      cookie: cdnCookie ?? '',
    );
  }

  Future<String> createDir({
    required String pid,
    required String name,
    required String cookie,
  }) async {
    final json = await _postForm(fileAddUrl, cookie, referer, {
      'pid': pid.isEmpty ? rootCid : pid,
      'cname': name,
    });
    _checkState(json, '创建文件夹失败');
    final inner = json['data'];
    final cid = '${json['cid'] ?? (inner is Map ? inner['cid'] : '') ?? ''}';
    if (cid.isEmpty) throw const Pan115Exception('创建文件夹失败');
    return cid;
  }

  // ---------- 上传 ----------

  /// 网页端上传：init 拿 OSS policy，再以 multipart 直传 OSS，返回 file_id。
  Future<String?> upload({
    required UploadIo io,
    required String pid,
    required String cookie,
  }) async {
    final source = io.source;
    if (source.size > uploadMaxSize) {
      throw const Pan115Exception('115 网页端单文件最大 5 GB，更大的文件请用官方客户端上传');
    }
    io.progress(UploadPhase.preparing, 0);
    final init = await _postForm(uploadInitUrl, cookie, referer, {
      'filename': source.name,
      'filesize': '${source.size}',
      'target': 'U_1_${pid.isEmpty ? rootCid : pid}',
      'path': '',
    });
    if (init.containsKey('state')) {
      _checkState(init, '获取上传地址失败');
    }

    final host = '${init['host'] ?? ''}';
    final object = '${init['object'] ?? ''}';
    final policy = '${init['policy'] ?? ''}';
    final accessId = '${init['accessid'] ?? ''}';
    final signature = '${init['signature'] ?? ''}';
    final callback = '${init['callback'] ?? ''}';
    final uri = Uri.tryParse(host);
    final hostName = uri?.host ?? '';
    if (!hostName.endsWith('.aliyuncs.com')) {
      throw const Pan115Exception('115 返回的上传服务器无效');
    }
    if (object.isEmpty ||
        policy.isEmpty ||
        accessId.isEmpty ||
        signature.isEmpty ||
        callback.isEmpty) {
      throw const Pan115Exception('115 上传凭据不完整');
    }

    final boundary = UploadMultipart.boundary();
    final fields = <String, String>{
      'name': source.name,
      'key': object,
      'policy': policy,
      'OSSAccessKeyId': accessId,
      'success_action_status': '200',
      'callback': callback,
      'signature': signature,
    };
    final totalLength = UploadMultipart.length(
      boundary: boundary,
      fields: fields,
      file: source,
      fileField: 'file',
    );
    final overhead = totalLength - source.size;
    final response = await const UploadHttp().send(
      method: 'POST',
      url: 'https://$hostName${uri?.path ?? ''}',
      headers: {
        'User-Agent': webUa,
        'Content-Type': 'multipart/form-data; boundary=$boundary',
      },
      body: UploadMultipart.stream(
        boundary: boundary,
        fields: fields,
        io: io,
        fileField: 'file',
      ),
      contentLength: totalLength,
      cancelToken: io.cancelToken,
      onSent: (sent) => io.progress(UploadPhase.uploading, sent - overhead),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Pan115Exception('文件上传失败（HTTP ${response.statusCode}）');
    }
    io.progress(UploadPhase.finishing, source.size);

    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(response.text);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {
      // 115 在部分成功场景会返回空/非 JSON，按 Kotlin 返回 null。
    }
    if (json == null) return null;
    if (json.containsKey('state') && json['state'] != true) {
      final error = '${json['error'] ?? ''}';
      throw Pan115Exception(error.isEmpty ? '115 上传失败' : error);
    }
    final data = json['data'];
    final inner = data is Map ? '${data['file_id'] ?? ''}' : '';
    if (inner.isNotEmpty) return inner;
    final top = '${json['file_id'] ?? ''}';
    return top.isEmpty ? null : top;
  }

  Future<void> rename({
    required String id,
    required String newName,
    required String cookie,
  }) async {
    final json = await _postForm(fileRenameUrl, cookie, referer, {
      'fid': id,
      'file_name': newName,
      'files_new_name[$id]': newName,
    });
    _checkState(json, '重命名失败');
  }

  Future<void> move({
    required List<String> fids,
    required String toPid,
    required String cookie,
  }) async {
    final fields = <String, String>{'pid': toPid.isEmpty ? rootCid : toPid};
    for (var i = 0; i < fids.length; i++) {
      fields['fid[$i]'] = fids[i];
    }
    final json = await _postForm(fileMoveUrl, cookie, referer, fields);
    _checkState(json, '移动失败');
  }

  Future<void> delete({
    required List<String> fids,
    required String pid,
    required String cookie,
  }) async {
    final fields = <String, String>{'pid': pid.isEmpty ? rootCid : pid};
    for (var i = 0; i < fids.length; i++) {
      fields['fid[$i]'] = fids[i];
    }
    fields['ignore_warn'] = '1';
    final json = await _postForm(fileDeleteUrl, cookie, referer, fields);
    _checkState(json, '删除失败');
  }

  Future<ShareInfo> createShare({
    required List<String> fileIds,
    required String duration,
    required String cookie,
  }) async {
    final userId = _cookieValue(cookie, 'UID') ?? '';
    if (userId.isEmpty) throw const Pan115Exception('缺少 115 用户 ID');
    final ids = fileIds.where((id) => id.isNotEmpty).join(',');
    if (ids.isEmpty) throw const Pan115Exception('请选择要分享的文件');
    // 首次分享协议确认（失败不阻塞）
    try {
      await _postForm(allowProtocolUrl, cookie, referer, {
        'action': 'pubshare',
      });
    } catch (_) {
      // 忽略
    }
    try {
      await _postForm(shareSendUrl, cookie, referer, {
        'user_id': userId,
        'file_ids': ids,
        'ignore_warn': '0',
      });
    } catch (_) {
      // 预检失败不阻塞真正创建
    }
    final json = await _postForm(shareSendUrl, cookie, referer, {
      'user_id': userId,
      'file_ids': ids,
      'ignore_warn': '1',
    });
    _checkState(json, '创建分享失败');
    final data = json['data'];
    String field(String name) {
      final fromData = data is Map ? '${data[name] ?? ''}' : '';
      return fromData.isNotEmpty ? fromData : '${json[name] ?? ''}';
    }

    final shareCode = field('share_code');
    if (shareCode.isEmpty) throw const Pan115Exception('创建分享失败：缺少 share_code');
    String? warning;
    var expiredType = 0;
    try {
      final update = await _postForm(shareUpdateUrl, cookie, referer, {
        'share_code': shareCode,
        'share_duration': duration,
      });
      if (update['state'] == true) {
        expiredType = _durationCode(duration);
      } else {
        expiredType = _durationCode(field('share_ex_duration'));
        warning = '分享有效期修改失败：${update['error'] ?? update['msg'] ?? '未知原因'}';
      }
    } catch (e) {
      warning = '分享有效期修改失败：$e';
    }
    return ShareInfo(
      shareUrl: field('share_url').isEmpty
          ? '$shareHost/s/$shareCode'
          : field('share_url'),
      passcode: field('receive_code').isEmpty
          ? field('sys_receive_code')
          : field('receive_code'),
      pwdId: shareCode,
      title: field('share_title'),
      expiredType: expiredType,
      warning: warning,
    );
  }

  Future<QuotaInfo> getQuota({required String cookie}) async {
    final (json, _) = await _getJson(indexInfoUrl, cookie, referer);
    _checkState(json, '获取空间信息失败');
    final data = json['data'];
    final space = data is Map ? data['space_info'] : null;
    if (space is! Map) throw const Pan115Exception('未返回空间信息');
    final total = space['all_total'];
    final used = space['all_use'];
    return QuotaInfo(
      used: used is Map ? _int(used['size']) : 0,
      total: total is Map ? _int(total['size']) : 0,
    );
  }

  void dispose() => _dio.close(force: true);

  // ---------- 内部 ----------

  List<ShareFile> _parsePersonalFiles(Map<String, dynamic> json) {
    final data = json['data'];
    if (data is! List) return const [];
    final result = <ShareFile>[];
    for (final item in data) {
      if (item is! Map<String, dynamic>) continue;
      final fid = '${item['fid'] ?? ''}';
      final isDir = fid.isEmpty;
      final id = isDir ? '${item['cid'] ?? ''}' : fid;
      if (id.isEmpty) continue;
      result.add(
        ShareFile(
          fid: id,
          name: '${item['n'] ?? ''}',
          size: isDir ? 0 : _int(item['s']),
          isDir: isDir,
          fidToken: '${item['pc'] ?? ''}',
          updatedAt: '${item['t'] ?? ''}',
          parentFid: isDir ? '${item['pid'] ?? ''}' : '${item['cid'] ?? ''}',
        ),
      );
    }
    return result;
  }

  List<ShareFile> _parseShareFiles(Map<String, dynamic> data) {
    final list = data['list'];
    if (list is! List) return const [];
    final result = <ShareFile>[];
    for (final item in list) {
      if (item is! Map<String, dynamic>) continue;
      final fid = '${item['fid'] ?? ''}';
      final isDir = _int(item['fc'] ?? (fid.isEmpty ? 0 : 1)) == 0;
      final id = isDir ? '${item['cid'] ?? ''}' : fid;
      if (id.isEmpty) continue;
      result.add(
        ShareFile(
          fid: id,
          name: '${item['n'] ?? ''}',
          size: isDir ? 0 : _int(item['s']),
          isDir: isDir,
          fidToken: '',
          updatedAt: '${item['t'] ?? ''}',
          parentFid: isDir ? '${item['pid'] ?? ''}' : '${item['cid'] ?? ''}',
        ),
      );
    }
    return result;
  }

  String _shareReferer(String shareCode, String receiveCode) =>
      '$shareHost/s/$shareCode${receiveCode.isEmpty ? '' : '?password=$receiveCode'}';

  Future<(Map<String, dynamic>, String?)> _getJson(
    String url,
    String cookie,
    String referer, {
    String userAgent = webUa,
  }) async {
    final response = await _dio.getUri(
      Uri.parse(url),
      options: Options(
        headers: _headers(cookie, referer, userAgent),
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    return (_decode(response), _downloadCookie(response));
  }

  Future<Map<String, dynamic>> _postForm(
    String url,
    String cookie,
    String referer,
    Map<String, String> fields, {
    String userAgent = webUa,
  }) async {
    final (json, _) = await _postFormWithCookie(
      url,
      cookie,
      referer,
      fields,
      userAgent: userAgent,
    );
    return json;
  }

  Future<(Map<String, dynamic>, String?)> _postFormWithCookie(
    String url,
    String cookie,
    String referer,
    Map<String, String> fields, {
    String userAgent = webUa,
  }) async {
    final body = fields.entries
        .map(
          (entry) =>
              '${Uri.encodeQueryComponent(entry.key)}=${Uri.encodeQueryComponent(entry.value)}',
        )
        .join('&');
    final response = await _dio.postUri(
      Uri.parse(url),
      data: body,
      options: Options(
        headers: {
          ..._headers(cookie, referer, userAgent),
          'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    return (_decode(response), _downloadCookie(response));
  }

  Map<String, String> _headers(String cookie, String referer, String ua) => {
    'User-Agent': ua,
    'Accept': 'application/json, text/plain, */*',
    'X-Requested-With': 'XMLHttpRequest',
    'Referer': referer,
    if (cookie.isNotEmpty) 'Cookie': cookie,
  };

  Map<String, dynamic> _decode(Response<dynamic> response) {
    final data = response.data;
    if (data is Map<String, dynamic>) return data;
    if (data is String && data.isNotEmpty) {
      try {
        final json = jsonDecode(data);
        if (json is Map<String, dynamic>) return json;
      } catch (_) {
        // 落到下面
      }
    }
    throw Pan115Exception('响应解析失败（HTTP ${response.statusCode}）');
  }

  void _checkState(Map<String, dynamic> json, String fallback) {
    if (json['state'] == true) return;
    final errno = _int(json['errno'] ?? json['errNo']);
    final raw = '${json['error'] ?? json['msg'] ?? ''}';
    final message = switch (errno) {
      990001 => '115 登录已过期，请重新登录',
      50028 => '文件过大，请使用 115 电脑端通道',
      50029 => '115 客户端版本过低',
      _ => raw.isEmpty ? fallback : raw,
    };
    throw Pan115Exception(
      '$message${errno != 0 ? '（errno $errno）' : ''}',
      errno,
    );
  }

  String? _downloadCookie(Response<dynamic> response) {
    final cookies = response.headers['set-cookie'] ?? const <String>[];
    String? fallback;
    for (final raw in cookies) {
      final pair = raw.split(';').first.trim();
      if (pair.isEmpty || !pair.contains('=')) continue;
      final name = pair.split('=').first;
      if (name.toLowerCase() == 'expires' ||
          name.toLowerCase() == 'path' ||
          name.toLowerCase() == 'domain') {
        continue;
      }
      fallback ??= pair;
      final match = RegExp(
        r'[;\s]path=([^;]+)',
        caseSensitive: false,
      ).firstMatch(raw);
      final path = match?.group(1)?.trim();
      if (path != null && path.isNotEmpty && path != '/') return pair;
    }
    return fallback;
  }

  static int _durationCode(String duration) => switch (duration) {
    '-1' => 101,
    '1' => 102,
    '3' => 103,
    '7' => 104,
    '15' => 105,
    _ => 0,
  };

  static String? _cookieValue(String cookie, String name) =>
      RegExp('(?:^|;\\s*)${RegExp.escape(name)}=([^;]+)')
          .firstMatch(cookie)
          ?.group(1)
          ?.trim();

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }

  static String _firstNonEmpty(List<String> values) {
    for (final value in values) {
      if (value.isNotEmpty) return value;
    }
    return '';
  }
}

/// 115 接口异常。
class Pan115Exception implements Exception {
  const Pan115Exception(this.message, [this.errno]);

  final String message;
  final int? errno;

  @override
  String toString() => message;
}
