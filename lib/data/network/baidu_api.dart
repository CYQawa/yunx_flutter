/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../upload/upload_http.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'baidu_upload.dart';
import 'http_client.dart';
import 'quark_models.dart';

/// 百度分享列表结果（xpan/share?method=list）。
class BaiduShareList {
  const BaiduShareList({
    required this.title,
    required this.shareId,
    required this.uk,
    required this.files,
  });

  final String title;
  final String shareId;
  final String uk;
  final List<ShareFile> files;
}

/// 百度转存结果。
class BaiduTransferResult {
  const BaiduTransferResult({required this.fsId, required this.path});

  final String fsId;
  final String path;
}

/// 百度网盘接口（Cookie 认证；分享 verify/list/transfer/locatedownload + 个人盘）。
class BaiduApi {
  BaiduApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;
  String? _bdstoken;

  static const String appId = '250528';
  static const String uaWeb =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
  static const String uaNetdisk =
      'netdisk;12.24.6;piano;android-android;16;JSbridge4.4.0;jointBridge;1.1.0';
  static const String uaApp =
      'netdisk;13.15.4;piano;android-android;16;JSbridge4.4.0;jointBridge;1.1.0;';
  static const String appVersion = '13.15.4';
  static const String tempDirName = 'YunX临时转存';
  static const int pageSize = 100;

  // ---------- 账号 ----------

  Future<String?> getBdstoken(String cookie) async {
    if (_bdstoken != null && _bdstoken!.isNotEmpty) return _bdstoken;
    final result = await _templateVariable(cookie, '["bdstoken"]');
    final token = '${result?['bdstoken'] ?? ''}';
    if (token.isEmpty) return null;
    _bdstoken = token;
    return token;
  }

  Future<String?> fetchNickname(String cookie) async {
    final result = await _templateVariable(cookie, '["username"]');
    final name = '${result?['username'] ?? ''}';
    return name.isEmpty ? null : name;
  }

  Future<Map<String, dynamic>?> _templateVariable(
    String cookie,
    String fields,
  ) async {
    try {
      final response = await _dio.getUri(
        Uri.parse(
          'https://pan.baidu.com/api/gettemplatevariable?clienttype=0'
          '&app_id=$appId&web=1&fields=${Uri.encodeQueryComponent(fields)}',
        ),
        options: Options(
          headers: {'Cookie': cookie, 'User-Agent': uaWeb},
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      );
      final json = _decode(response);
      if (_int(json['errno']) != 0) return null;
      final result = json['result'];
      return result is Map<String, dynamic> ? result : null;
    } catch (_) {
      return null;
    }
  }

  // ---------- 分享 ----------

  /// 验证提取码，返回 randsk（sekey）。
  Future<String> verifyShare({
    required String surl,
    required String pwd,
    required String cookie,
  }) async {
    final response = await _dio.postUri(
      Uri.parse('https://pan.baidu.com/share/verify?surl=$surl'),
      data: 'pwd=${Uri.encodeQueryComponent(pwd)}&vcode_str=&vcode=',
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': uaWeb,
          'Referer': 'https://pan.baidu.com/s/$surl',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    _checkErrno(json, '提取码验证失败');
    final sekey = '${json['randsk'] ?? ''}';
    if (sekey.isEmpty) throw const BaiduApiException('未获取到分享访问凭证');
    return sekey;
  }

  /// 列出分享目录；`dir` 根目录传 `/`。
  Future<BaiduShareList> listShare({
    required String surl,
    required String sekey,
    required String dir,
    required String cookie,
    int page = 1,
  }) async {
    final isRoot = dir.isEmpty || dir == '/';
    final sekeyPart = sekey.isEmpty ? '' : '&sekey=$sekey';
    final uri = Uri.parse(
      'https://pan.baidu.com/rest/2.0/xpan/share?method=list'
      '&shorturl=$surl&page=$page&num=100'
      '&root=${isRoot ? '1' : '0'}'
      '&dir=${Uri.encodeQueryComponent(dir.isEmpty ? '/' : dir)}$sekeyPart',
    );
    final authCookie = sekey.isNotEmpty && !cookie.contains('BDCLND=')
        ? '$cookie; BDCLND=$sekey'
        : cookie;
    final response = await _dio.getUri(
      uri,
      options: Options(
        headers: {
          'Cookie': authCookie,
          'User-Agent': uaWeb,
          'Referer': 'https://pan.baidu.com/s/$surl',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    final errno = _int(json['errno']);
    if (errno != 0) {
      if (sekey.isEmpty) {
        throw BaiduApiException(
          errno == -6 ? '该分享需要登录或提取码（errno $errno）' : '该分享需要提取码（errno $errno）',
        );
      }
      _checkErrno(json, '获取分享文件列表失败');
    }
    final list = json['list'];
    final files = <ShareFile>[
      if (list is List)
        for (final item in list)
          if (item is Map<String, dynamic>) _shareFile(item),
    ];
    return BaiduShareList(
      title: '${json['title'] ?? ''}',
      shareId: '${json['share_id'] ?? ''}',
      uk: '${json['uk'] ?? ''}',
      files: files,
    );
  }

  ShareFile _shareFile(Map<String, dynamic> item) {
    final isDir = '${item['isdir'] ?? ''}' == '1';
    final path = '${item['path'] ?? ''}';
    return ShareFile(
      fid: isDir ? path : '${item['fs_id'] ?? ''}',
      name: '${item['server_filename'] ?? ''}',
      size: _int(item['size']),
      isDir: isDir,
      fidToken: '',
      updatedAt: '${item['server_mtime'] ?? ''}',
      parentFid: path,
    );
  }

  // ---------- 转存 / 直链 ----------

  Future<BaiduTransferResult> transfer({
    required String shareId,
    required String uk,
    required String sekey,
    required String fsId,
    required String toDir,
    required String cookie,
  }) async {
    final bdstoken = await getBdstoken(cookie);
    if (bdstoken == null) throw const BaiduApiException('获取 bdstoken 失败');
    final uri = Uri.parse(
      'https://pan.baidu.com/share/transfer?shareid=$shareId&from=$uk'
      '&channel=chunlei&sekey=$sekey&ondup=newcopy&web=1'
      '&app_id=$appId&bdstoken=$bdstoken&clienttype=0',
    );
    final authCookie = cookie.contains('BDCLND=')
        ? cookie
        : '$cookie; BDCLND=$sekey';
    final response = await _dio.postUri(
      uri,
      data:
          'fsidlist=${Uri.encodeQueryComponent('["$fsId"]')}'
          '&path=${Uri.encodeQueryComponent(toDir)}',
      options: Options(
        headers: {
          'Cookie': authCookie,
          'User-Agent': uaWeb,
          'Origin': 'https://pan.baidu.com',
          'Referer': 'https://pan.baidu.com/s/',
          'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    _checkErrno(json, '转存失败');
    final extra = json['extra'];
    final list = extra is Map ? extra['list'] : null;
    final first = list is List && list.isNotEmpty ? list.first : null;
    if (first is! Map) throw const BaiduApiException('转存失败：未返回新文件');
    final fsIdNew = '${first['to_fs_id'] ?? ''}';
    if (fsIdNew.isEmpty) throw const BaiduApiException('转存失败：未返回新文件');
    final path = '${first['to'] ?? ''}';
    return BaiduTransferResult(
      fsId: fsIdNew,
      path: path.isEmpty ? '$toDir/' : path,
    );
  }

  Future<String> locateDownload({
    required String path,
    required String cookie,
  }) async {
    final time = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final uri = Uri.parse(
      'https://d.pcs.baidu.com/rest/2.0/pcs/file?method=locatedownload'
      '&app_id=$appId&clienttype=17&ver=4.0&ant=1&check_blue=1&es=1&esl=1'
      '&apn_id=1_-1&freeisp=0&queryfree=0&use=1&dtype=1&eck=1&ehps=1'
      '&err_ver=1.0&network_type=WIFI&channel=0'
      '&path=${Uri.encodeQueryComponent(path)}&time=$time'
      '&rand=5ed606e9da222cde0474cdf70eda884b'
      '&devuid=0F1E9FC2E084472DA5A61C4CF4C759AF'
      '&cuid=0F1E9FC2E084472DA5A61C4CF4C759AF'
      '&deviceid=348642637967375013'
      '&psign=860a071f77c860e8cea06e4e54c518f3'
      '&version=2.2.111.34&version_app=12.24.6&vip=0',
    );
    final response = await _dio.postUri(
      uri,
      data: '0',
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': uaNetdisk,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    _checkErrno(json, '获取高速下载直链失败');
    final urls = json['urls'];
    final candidates = <Map<String, dynamic>>[
      if (urls is List)
        for (final item in urls)
          if (item is Map<String, dynamic> && '${item['url'] ?? ''}'.isNotEmpty)
            item,
    ];
    if (candidates.isEmpty) {
      throw const BaiduApiException('没有可用的下载直链');
    }
    final plain =
        candidates.where((item) => _int(item['encrypt']) == 0).toList()
          ..sort((a, b) {
            final aHttps = '${a['url']}'.startsWith('https');
            final bHttps = '${b['url']}'.startsWith('https');
            return aHttps == bHttps ? 0 : (aHttps ? -1 : 1);
          });
    final https = candidates
        .where((item) => '${item['url']}'.startsWith('https'))
        .toList();
    final chosen = plain.isNotEmpty
        ? plain.first
        : (https.isNotEmpty ? https.first : candidates.first);
    return '${chosen['url']}';
  }

  Future<String> fileMetasDlink({
    required String fsId,
    required String cookie,
  }) async {
    final bdstoken = await getBdstoken(cookie);
    if (bdstoken == null) throw const BaiduApiException('获取 bdstoken 失败');
    final uri = Uri.parse(
      'https://pan.baidu.com/api/filemetas?dlink=1'
      '&fsids=${Uri.encodeQueryComponent('["$fsId"]')}'
      '&bdstoken=$bdstoken&clienttype=0&app_id=$appId&web=1',
    );
    final response = await _dio.getUri(
      uri,
      options: Options(
        headers: {'Cookie': cookie, 'User-Agent': uaWeb},
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    _checkErrno(json, '获取下载直链失败');
    final info = json['info'];
    final first = info is List && info.isNotEmpty ? info.first : null;
    final link = first is Map ? '${first['dlink'] ?? ''}' : '';
    if (link.isEmpty) throw const BaiduApiException('没有可用的下载直链');
    return link;
  }

  // ---------- 个人盘 ----------

  Future<List<ShareFile>> listCloudFiles({
    required String dir,
    required String cookie,
  }) async {
    try {
      return await _fetchPersonalList(dir, cookie, app: true);
    } catch (_) {
      return _fetchPersonalList(dir, cookie, app: false);
    }
  }

  Future<List<ShareFile>> _fetchPersonalList(
    String dir,
    String cookie, {
    required bool app,
  }) async {
    final files = <ShareFile>[];
    final seen = <String>{};
    for (var page = 0; page < 100; page++) {
      final url = _listPageUrl(dir, cookie, app, page);
      final response = await _dio.getUri(
        Uri.parse(url),
        options: Options(
          headers: {
            'Cookie': cookie,
            'User-Agent': app ? uaApp : uaWeb,
            if (!app) 'Referer': 'https://pan.baidu.com/disk/main',
          },
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      );
      final json = _decode(response);
      final errno = _int(json['errno']);
      if (errno != 0) throw BaiduApiException(_listError(json));
      final list = json['list'];
      if (list is! List) {
        throw const BaiduApiException('文件列表响应不完整');
      }
      var fresh = 0;
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final path = '${item['path'] ?? ''}';
        final fid = '${item['fs_id'] ?? ''}';
        final key = fid.isEmpty ? path : fid;
        if (key.isEmpty || !seen.add(key)) continue;
        fresh++;
        final thumbs = item['thumbs'];
        String thumb = '';
        if (thumbs is Map) {
          thumb = '${thumbs['url3'] ?? ''}';
          if (thumb.isEmpty) thumb = '${thumbs['url2'] ?? ''}';
          if (thumb.isEmpty) thumb = '${thumbs['url1'] ?? ''}';
        }
        files.add(
          ShareFile(
            fid: fid,
            name: '${item['server_filename'] ?? ''}',
            size: _int(item['size']),
            isDir: _int(item['isdir']) == 1,
            fidToken: path,
            updatedAt: '${item['server_mtime'] ?? ''}',
            parentFid: dir,
            thumbnail: thumb.startsWith('https://')
                ? FileThumbnail(
                    url: thumb,
                    headers: {
                      'User-Agent': uaNetdisk,
                      'Referer': 'https://yun.baidu.com/',
                    },
                  )
                : null,
          ),
        );
      }
      if (list.length < pageSize || fresh == 0) break;
    }
    return files;
  }

  String _listPageUrl(String dir, String cookie, bool app, int page) {
    final encoded = Uri.encodeQueryComponent(dir);
    if (app) {
      final uid =
          '${_md5(_cookieValue(cookie, 'BDUSS') ?? '').toUpperCase()}|0';
      return 'https://pan.baidu.com/api/list?clienttype=1&app_id=$appId'
          '&version=$appVersion&channel=&bdstoken=${_md5(_cookieValue(cookie, 'BDUSS') ?? '')}'
          '&devuid=$uid&cuid=$uid&apn_id=0_0&freeisp=0&queryfree=2'
          '&start=${page * pageSize}&limit=$pageSize&preset=0'
          '&order=time&desc=1&dir=$encoded';
    }
    return 'https://pan.baidu.com/api/list?channel=chunlei&clienttype=0'
        '&app_id=$appId&web=1&page=${page + 1}&num=$pageSize'
        '&order=time&desc=1&dir=$encoded';
  }

  String _listError(Map<String, dynamic> json) {
    final errno = _int(json['errno']);
    final message = ['err_msg', 'errmsg', 'show_msg']
        .map((key) => '${json[key] ?? ''}')
        .firstWhere(
          (value) => value.isNotEmpty && value != 'null',
          orElse: () => '',
        );
    return '文件列表失败（errno $errno）${message.isEmpty ? '' : '：$message'}'
        '${errno == -6 ? '，登录可能已过期' : ''}';
  }

  Future<String?> createDir({
    required String path,
    required String cookie,
  }) async {
    final bdstoken = await getBdstoken(cookie);
    if (bdstoken == null) return null;
    final response = await _dio.postUri(
      Uri.parse(
        'https://pan.baidu.com/api/create?a=commit&channel=chunlei&web=1'
        '&app_id=$appId&clienttype=0&bdstoken=$bdstoken',
      ),
      data:
          'path=${Uri.encodeQueryComponent(path)}&isdir=1&size'
          '&block_list=%5B%5D&method=post&dataType=json',
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': uaNetdisk,
          'Referer': 'https://yun.baidu.com/disk/main',
          'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    return _int(json['errno']) == 0 ? path : null;
  }

  // ---------- 上传 ----------

  /// 上传单个文件（对齐 Android 版 BaiduApi.upload）。
  ///
  /// [parentPath] 是目标目录的完整路径（根目录为 `/`），不是 fid。
  Future<void> upload({
    required UploadIo io,
    required UploadSource source,
    required String parentPath,
    required String cookie,
  }) async {
    if (source.size <= 0) {
      throw const UploadException('百度网盘不支持上传空文件');
    }
    final bdstoken = await getBdstoken(cookie);
    if (bdstoken == null) {
      throw const UploadException('获取百度会话令牌失败，请重新登录');
    }
    io.cancelToken.throwIfCancelled();
    io.progress(UploadPhase.preparing, 0);
    final parent = parentPath.replaceAll(RegExp(r'/+$'), '');
    final path = '$parent/${source.name}';

    try {
      final blocks = <String>[];
      for (final (start, end) in BaiduUploadPlan.blockRanges(source.size)) {
        io.cancelToken.throwIfCancelled();
        blocks.add(await io.digest('MD5', start: start, end: end));
        io.progress(UploadPhase.preparing, end);
      }
      final contentMd5 = await io.digest('MD5');
      final sliceMd5 = await io.digest(
        'MD5',
        start: 0,
        end: min(source.size, BaiduUploadPlan.sliceMd5Limit),
      );
      io.progress(UploadPhase.preparing, source.size);
      io.cancelToken.throwIfCancelled();

      final params = BaiduUploadPlan.params(bdstoken: bdstoken);
      final pre = await _postUploadForm(
        url: 'https://pan.baidu.com/api/precreate?$params',
        body: BaiduUploadPlan.precreateBody(
          path: path,
          size: source.size,
          blockMd5: blocks,
          contentMd5: contentMd5,
          sliceMd5: sliceMd5,
        ),
        cookie: cookie,
      );
      _checkErrno(pre, '创建上传任务失败');

      // return_type == 2：服务端已有相同文件，秒传完成。
      if (_int(pre['return_type']) == 2) {
        io.progress(UploadPhase.finishing, source.size);
        return;
      }

      final uploadId = '${pre['uploadid'] ?? ''}';
      if (uploadId.isEmpty) {
        throw const UploadException('百度未创建上传任务');
      }
      final rawNeeded = pre['block_list'];
      if (rawNeeded is! List) {
        throw const UploadException('百度未返回待上传分段');
      }
      final needed = rawNeeded;
      var servers = const <String>[];
      if (needed.isNotEmpty) {
        servers = await _uploadServers(
          cookie: cookie,
          bdstoken: bdstoken,
          uploadsign: '${pre['uploadsign'] ?? ''}',
        );
        if (servers.isEmpty) {
          throw const UploadException('百度未返回可用上传节点，请稍后重试');
        }
      }

      final uploaded = <int>{};
      for (var position = 0; position < needed.length; position++) {
        io.cancelToken.throwIfCancelled();
        final rawIndex = needed[position];
        final index = rawIndex is int
            ? rawIndex
            : (int.tryParse('$rawIndex') ?? -1);
        if (index < 0 || index >= blocks.length || !uploaded.add(index)) {
          throw const UploadException('百度返回的上传分段序号无效');
        }
        final start = index * BaiduUploadPlan.chunkSize;
        final end = min(source.size, start + BaiduUploadPlan.chunkSize);
        final response = await _sendUploadPart(
          url: BaiduUploadPlan.superfileUrl(
            server: servers.first,
            params: params,
            path: path,
            uploadId: uploadId,
            partSeq: index,
          ),
          cookie: cookie,
          mimeType: source.mimeType,
          io: io,
          start: start,
          end: end,
        );
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw UploadException('文件上传失败（HTTP ${response.statusCode}）');
        }
        final Object? partJson;
        try {
          partJson = jsonDecode(response.text);
        } catch (_) {
          throw const UploadException('百度上传分段响应异常，请重试');
        }
        if (partJson is! Map) {
          throw const UploadException('百度上传分段响应异常，请重试');
        }
        final remoteMd5 = '${partJson['md5'] ?? ''}';
        if (remoteMd5.toLowerCase() != blocks[index].toLowerCase()) {
          throw const UploadException('百度上传分段校验失败，请重试');
        }
      }

      io.progress(UploadPhase.finishing, source.size);
      io.cancelToken.throwIfCancelled();
      final commit = await _postUploadForm(
        url: 'https://pan.baidu.com/api/create?a=commit&$params',
        body: BaiduUploadPlan.commitBody(
          path: path,
          size: source.size,
          uploadId: uploadId,
          blockMd5: blocks,
          localMtime: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        ),
        cookie: cookie,
      );
      _checkErrno(commit, '合并上传分段失败');
    } on UploadException {
      rethrow;
    } on BaiduApiException catch (error) {
      throw UploadException(error.message);
    } on DioException catch (error) {
      if (io.cancelToken.isCancelled) {
        throw const UploadException('已取消上传', cancelled: true);
      }
      throw UploadException(error.message ?? '网络请求失败');
    }
  }

  Future<Map<String, dynamic>> _postUploadForm({
    required String url,
    required String body,
    required String cookie,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(url),
      data: body,
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': uaNetdisk,
          'Referer': 'https://yun.baidu.com/disk/main',
          'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    return _decode(response);
  }

  Future<List<String>> _uploadServers({
    required String cookie,
    required String bdstoken,
    required String uploadsign,
  }) async {
    try {
      final response = await _dio.getUri(
        Uri.parse(
          BaiduUploadPlan.locateUploadUrl(
            bdstoken: bdstoken,
            uploadsign: uploadsign,
          ),
        ),
        options: Options(
          headers: {'Cookie': cookie, 'User-Agent': uaNetdisk},
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      );
      return BaiduUploadPlan.uploadServers(_decode(response));
    } catch (_) {
      return const [];
    }
  }

  Future<UploadHttpResponse> _sendUploadPart({
    required String url,
    required String cookie,
    required String mimeType,
    required UploadIo io,
    required int start,
    required int end,
  }) async {
    var attempt = 0;
    while (true) {
      io.cancelToken.throwIfCancelled();
      try {
        return await const UploadHttp().send(
          method: 'POST',
          url: url,
          headers: {
            'Cookie': cookie,
            'User-Agent': uaNetdisk,
            'Content-Type': mimeType,
          },
          body: io.open(start: start, end: end),
          contentLength: end - start,
          cancelToken: io.cancelToken,
          onSent: (sent) => io.progress(UploadPhase.uploading, start + sent),
        );
      } on UploadException catch (error) {
        if (error.cancelled || io.cancelToken.isCancelled) {
          throw const UploadException('已取消上传', cancelled: true);
        }
        // 与 Kotlin 一致：网络失败重试一次。
        if (attempt >= 1) rethrow;
        attempt++;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  Future<void> renameFile({
    required String path,
    required String newName,
    required String cookie,
  }) async {
    final bdstoken = await getBdstoken(cookie);
    if (bdstoken == null) throw const BaiduApiException('获取 bdstoken 失败');
    final filelist = '[{"path":"$path","newname":"$newName"}]';
    final response = await _dio.postUri(
      Uri.parse(
        'https://yun.baidu.com/api/filemanager?async=0&onnest=fail&opera=rename'
        '&bdstoken=$bdstoken&clienttype=0&app_id=$appId&web=1',
      ),
      data: 'filelist=${Uri.encodeQueryComponent(filelist)}',
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': uaNetdisk,
          'Content-Type': 'application/x-www-form-urlencoded',
          'Referer': 'https://yun.baidu.com/disk/main',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    _checkErrno(json, '重命名失败');
  }

  Future<void> moveFiles({
    required List<String> paths,
    required String dest,
    required String cookie,
  }) async {
    final bdstoken = await getBdstoken(cookie);
    if (bdstoken == null) throw const BaiduApiException('获取 bdstoken 失败');
    final items = paths
        .map((path) {
          final name = path.split('/').last;
          return '{"path":"$path","dest":"$dest","newname":"$name"}';
        })
        .join(',');
    final response = await _dio.postUri(
      Uri.parse(
        'https://pan.baidu.com/api/filemanager?async=2&onnest=fail&opera=move'
        '&bdstoken=$bdstoken&clienttype=0&app_id=$appId&web=1',
      ),
      data: 'filelist=${Uri.encodeQueryComponent('[$items]')}',
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': uaNetdisk,
          'Content-Type': 'application/x-www-form-urlencoded',
          'Referer': 'https://yun.baidu.com/disk/main',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    _checkErrno(_decode(response), '移动失败');
  }

  Future<void> deleteFiles({
    required List<String> paths,
    required String cookie,
  }) async {
    final bdstoken = await getBdstoken(cookie);
    if (bdstoken == null) throw const BaiduApiException('获取 bdstoken 失败');
    final json = jsonEncode(paths);
    final response = await _dio.postUri(
      Uri.parse(
        'https://pan.baidu.com/api/filemanager?async=2&onnest=fail&opera=delete'
        '&bdstoken=$bdstoken&newVerify=1&clienttype=0&app_id=$appId&web=1',
      ),
      data: 'filelist=${Uri.encodeQueryComponent(json)}',
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': uaNetdisk,
          'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
          'Referer': 'https://yun.baidu.com/disk/main',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    _checkErrno(_decode(response), '删除失败');
  }

  Future<void> deleteFile({required String path, required String cookie}) =>
      deleteFiles(paths: [path], cookie: cookie);

  Future<ShareInfo> createShare({
    required List<String> fsIds,
    required int period,
    required String pwd,
    required String cookie,
  }) async {
    final bdstoken = await getBdstoken(cookie);
    if (bdstoken == null) throw const BaiduApiException('获取 bdstoken 失败');
    final fileIds = '[${fsIds.join(',')}]';
    final response = await _dio.postUri(
      Uri.parse(
        'https://pan.baidu.com/share/set?channel=chunlei&web=1'
        '&app_id=$appId&bdstoken=$bdstoken&clienttype=0',
      ),
      data:
          'fid_list=${Uri.encodeQueryComponent(fileIds)}'
          '&schannel=4&channel_list=%5B%5D&period=$period'
          '&pwd=${Uri.encodeQueryComponent(pwd)}',
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': uaNetdisk,
          'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
          'Referer': 'https://yun.baidu.com/disk/main',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    _checkErrno(json, '创建分享失败');
    final link = '${json['shorturl'] ?? json['link'] ?? ''}';
    if (link.isEmpty) throw const BaiduApiException('创建分享失败：未返回链接');
    return ShareInfo(
      shareUrl: link,
      passcode: pwd,
      pwdId: '${json['shareid'] ?? ''}',
      title: '',
      expiredType: _int(json['expiredType']),
    );
  }

  Future<QuotaInfo> getQuota(String cookie) async {
    final response = await _dio.getUri(
      Uri.parse(
        'https://yun.baidu.com/api/quota?clienttype=0&app_id=$appId'
        '&web=1&channel=chunlei&version=${DateTime.now().millisecondsSinceEpoch}',
      ),
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': uaNetdisk,
          'X-Requested-With': 'XMLHttpRequest',
          'Referer': 'https://yun.baidu.com/disk/main',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final json = _decode(response);
    _checkErrno(json, '获取空间信息失败');
    return QuotaInfo(used: _int(json['used']), total: _int(json['total']));
  }

  void dispose() => _dio.close(force: true);

  // ---------- 工具 ----------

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
    throw BaiduApiException('响应解析失败（HTTP ${response.statusCode}）');
  }

  void _checkErrno(Map<String, dynamic> json, String fallback) {
    final errno = _int(json['errno']);
    if (errno == 0) return;
    final message = ['err_msg', 'errmsg', 'show_msg']
        .map((key) => '${json[key] ?? ''}')
        .firstWhere(
          (value) => value.isNotEmpty && value != 'null',
          orElse: () => '',
        );
    throw BaiduApiException(
      message.isEmpty ? '$fallback（errno $errno）' : '$fallback：$message',
      errno,
    );
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }

  static String _md5(String input) =>
      md5.convert(utf8.encode(input)).toString();

  static String? _cookieValue(String cookie, String name) =>
      RegExp('(?:^|;\\s*)${RegExp.escape(name)}=([^;]+)')
          .firstMatch(cookie)
          ?.group(1)
          ?.trim();
}

/// 百度接口异常。
class BaiduApiException implements Exception {
  const BaiduApiException(this.message, [this.errno]);

  final String message;
  final int? errno;

  @override
  String toString() => message;
}
