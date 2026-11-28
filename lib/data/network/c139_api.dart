/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../upload/upload_http.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'aes_ecb.dart';
import 'http_client.dart';
import 'quark_models.dart';

/// 139 网盘接口（分享 AES-CBC + 个人盘 mcloud-sign）。
class C139Api {
  C139Api({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;
  final Random _random = Random();

  static const String shareBase = 'https://share-kd-njs.yun.139.com';
  static const String cloudBase = 'https://personal-kd-njs.yun.139.com';
  static const String shareAesKey = 'PVGDwmcvfs1uV3d1';
  static const String shareGeneralUrl =
      '$shareBase/yun-share/richlifeApp/devapp/IOutLink/getOutLinkGeneral';
  static const String shareListUrl =
      '$shareBase/yun-share/richlifeApp/devapp/IOutLink/getOutLinkInfoV6';
  static const String shareLinkUrl =
      '$shareBase/yun-share/richlifeApp/devapp/IOutLink/dlFromOutLinkV3';
  static const String fileListUrl = '$cloudBase/hcy/file/list';
  static const String fileCreateUrl = '$cloudBase/hcy/file/create';
  static const String fileUploadCreateUrl = '$cloudBase/hcy/file/create';
  static const String fileUploadUrl = '$cloudBase/hcy/file/getUploadUrl';
  static const String fileUploadCompleteUrl = '$cloudBase/hcy/file/complete';
  static const String fileUpdateUrl = '$cloudBase/hcy/file/update';
  static const String batchMoveUrl = '$cloudBase/hcy/file/batchMove';
  static const String batchTrashUrl = '$cloudBase/hcy/recyclebin/batchTrash';
  static const String downloadUrl = '$cloudBase/hcy/file/getDownloadUrl';
  static const String taskUrl = '$cloudBase/hcy/task/get';
  static const String outlinkCreateUrl =
      'https://yun.139.com/orchestration/personalCloud-rebuild/outlink/v1.0/getOutLink';
  static const String quotaUrl =
      'https://user-njs.yun.139.com/user/disk/quota/detail';

  static const String mobileUa =
      'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/150.0.0.0 Mobile Safari/537.36';
  static const String pcUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';
  static const String deviceInfo =
      '||3|12.27.0|||||chrome 150.0.0.0|360X444|zh-cn|||';
  static const String channel = '10245500';
  static const String mmSource = '0002';

  // ---------- 分享 ----------

  Future<String?> getOutLinkTitle(String linkId) async {
    final data = await _shareGeneral(linkId);
    final general = data?['getOutLinkGeneralResp'];
    final list = general is Map ? general['outLinkGeneral'] : null;
    if (list is! List || list.isEmpty) return null;
    final first = list.first;
    final title = first is Map ? '${first['lkName'] ?? ''}' : '';
    return title.isEmpty ? null : title;
  }

  Future<String?> getOutLinkPassword(String linkId) async {
    final data = await _shareGeneral(linkId);
    final general = data?['getOutLinkGeneralResp'];
    final list = general is Map ? general['outLinkGeneral'] : null;
    if (list is! List || list.isEmpty) return null;
    final first = list.first;
    final pwd = first is Map ? '${first['passwd'] ?? ''}' : '';
    return pwd.isEmpty ? null : pwd;
  }

  Future<Map<String, dynamic>?> _shareGeneral(String linkId) async {
    final plain = jsonEncode({
      'getOutLinkGeneralReq': {'linkID': linkId, 'isPasswd': 1, 'account': ''},
    });
    try {
      final json = await _sharePostAnonymous(shareGeneralUrl, plain);
      if (!_shareOk(json)) return null;
      final data = json['data'];
      if (data is Map<String, dynamic>) return data;
    } catch (_) {
      // 标题/提取码失败不影响主链路
    }
    return null;
  }

  Future<List<ShareFile>> getShareFiles({
    required String linkId,
    required String pcaId,
    required String passwd,
    int begin = 1,
    int end = 200,
  }) async {
    final plain = jsonEncode({
      'getOutLinkInfoReq': {
        'account': '',
        'linkID': linkId,
        'passwd': passwd,
        'caSrt': 1,
        'coSrt': 1,
        'srtDr': 0,
        'bNum': begin,
        'pCaID': pcaId,
        'eNum': end,
      },
    });
    final json = await _sharePostAnonymous(shareListUrl, plain);
    final resultCode = '${json['resultCode'] ?? ''}';
    if (resultCode.isNotEmpty && resultCode != '0') {
      throw C139Exception('${json['desc'] ?? '获取文件列表失败（$resultCode）'}');
    }
    if (json['success'] == false) {
      throw C139Exception('${json['desc'] ?? '获取文件列表失败'}');
    }
    final data = json['data'];
    if (data is! Map<String, dynamic>) return const [];
    final files = <ShareFile>[];
    final folders = data['caLst'];
    if (folders is List) {
      for (final item in folders) {
        if (item is! Map<String, dynamic>) continue;
        files.add(
          ShareFile(
            fid: '${item['caID'] ?? ''}',
            name: '${item['caName'] ?? ''}',
            size: 0,
            isDir: true,
            fidToken: '',
            updatedAt: '${item['udTime'] ?? item['ctTime'] ?? ''}',
            parentFid: pcaId,
          ),
        );
      }
    }
    final items = data['coLst'];
    if (items is List) {
      for (final item in items) {
        if (item is! Map<String, dynamic>) continue;
        files.add(
          ShareFile(
            fid: '${item['coID'] ?? ''}',
            name: '${item['coName'] ?? ''}',
            size: _int(item['coSize']),
            isDir: item['isdir'] == true || _int(item['coType']) == 2,
            fidToken: '',
            updatedAt: '${item['udTime'] ?? item['ctTime'] ?? ''}',
            parentFid: pcaId,
          ),
        );
      }
    }
    return files;
  }

  Future<DownloadLink> getShareDownloadLink({
    required String coId,
    required String linkId,
    required String account,
    required String authorization,
  }) async {
    final plain = jsonEncode({
      'dlFromOutLinkReqV3': {
        'account': account,
        'linkID': linkId,
        'coIDLst': {
          'item': [coId],
        },
        'commonAccountInfo': {'account': account, 'accountType': 1},
      },
    });
    final json = await _sharePostEncrypted(shareLinkUrl, plain, authorization);
    final resultCode = '${json['resultCode'] ?? ''}';
    if (resultCode.isNotEmpty && resultCode != '0') {
      throw C139Exception('${json['desc'] ?? '获取下载直链失败（$resultCode）'}');
    }
    if (json['success'] == false) {
      throw C139Exception('${json['desc'] ?? '获取下载直链失败'}');
    }
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const C139Exception('未返回下载信息');
    }
    final url = '${data['redrUrl'] ?? ''}';
    if (url.isEmpty) throw const C139Exception('未返回下载地址');
    return DownloadLink(
      fid: coId,
      fileName: '${data['fileName'] ?? data['coName'] ?? coId}',
      url: url,
      size: _int(data['coSize'] ?? data['size']),
      cookie: '',
    );
  }

  // ---------- 个人网盘 ----------

  Future<String> createTransferTask({
    required List<String> coIds,
    required String toFolderId,
    required String linkId,
    required String account,
    required String authorization,
  }) async {
    final plain = jsonEncode({
      'createOuterLinkBatchOprTaskReq': {
        'msisdn': account,
        'ownerAccount': '',
        'taskType': 1,
        'taskInfo': {
          'contentInfoList': [for (final id in coIds) '/$id'],
          'catalogInfoList': <String>[],
          'newCatalogID': toFolderId,
          'linkID': linkId,
          'newCatalogName': '手机图片',
          'needPassword': true,
        },
        'linkID': linkId,
        'needPassword': true,
      },
      'commonAccountInfo': {'account': account, 'accountType': 1},
    });
    final json = await _sharePostEncrypted(
      '$shareBase/yun-share/richlifeApp/devapp/IBatchOprTask/createOuterLinkBatchOprTask',
      plain,
      authorization,
    );
    final code = '${json['resultCode'] ?? json['code'] ?? ''}';
    if (code.isNotEmpty && code != '0') {
      throw C139Exception('${json['desc'] ?? '创建转存任务失败（$code）'}');
    }
    final data = json['data'];
    final taskId = data is Map ? '${data['taskID'] ?? ''}' : '';
    if (taskId.isEmpty) throw const C139Exception('创建转存任务失败');
    return taskId;
  }

  Future<Map<String, String>> queryTransferTask({
    required String taskId,
    required String account,
    required String authorization,
  }) async {
    final plain = jsonEncode({
      'queryBatchOprTaskDetailReq': {
        'taskID': taskId,
        'msisdn': account,
        'commonAccountInfo': {'account': account, 'accountType': 1},
      },
    });
    final json = await _sharePostEncrypted(
      '$shareBase/yun-share/richlifeApp/devapp/IBatchOprTask/queryBatchOprTaskDetail',
      plain,
      authorization,
    );
    final code = '${json['resultCode'] ?? json['code'] ?? ''}';
    if (code.isNotEmpty && code != '0') {
      throw C139Exception('${json['desc'] ?? '查询转存任务失败（$code）'}');
    }
    final data = json['data'];
    if (data is! Map<String, dynamic>) return const {};
    final content = data['contentList'];
    final list = content is Map ? content['idRspInfo'] : null;
    final mapping = <String, String>{};
    if (list is List) {
      for (final item in list) {
        if (item is! Map) continue;
        if ('${item['reason'] ?? ''}' != '0000') continue;
        final src = '${item['srcId'] ?? ''}';
        final rst = '${item['rstId'] ?? ''}';
        if (src.isNotEmpty && rst.isNotEmpty) mapping[src] = rst;
      }
    }
    return mapping;
  }

  Future<List<ShareFile>> listCloudFiles({
    required String parentFileId,
    required String cookie,
  }) async {
    final authorization = _authorization(cookie);
    if (authorization == null) {
      throw const C139Exception('缺少 139 authorization');
    }
    final all = <ShareFile>[];
    final seen = <String>{};
    String? cursor;
    for (var page = 0; page < 200; page++) {
      final req = {
        'pageInfo': {'pageSize': 100, 'pageCursor': cursor},
        'orderBy': 'updated_at',
        'orderDirection': 'DESC',
        'parentFileId': parentFileId,
        'imageThumbnailStyleList': ['Small', 'Large'],
      };
      final json = await _cloudPost(
        fileListUrl,
        jsonEncode(req),
        authorization,
      );
      _checkCloud(json, '获取文件列表失败');
      final data = json['data'];
      if (data is! Map<String, dynamic>) break;
      final items = data['items'];
      if (items is List) {
        for (final item in items) {
          if (item is! Map<String, dynamic>) continue;
          final fid = '${item['fileId'] ?? ''}';
          if (fid.isEmpty || !seen.add(fid)) continue;
          all.add(_cloudFile(item, parentFileId));
        }
      }
      final next = data['nextPageCursor'];
      if (next == null || '$next'.isEmpty || '$next' == 'null') break;
      if ('$next' == cursor) break;
      cursor = '$next';
    }
    return all;
  }

  ShareFile _cloudFile(Map<String, dynamic> item, String parent) {
    final thumbs = item['thumbnailUrls'];
    String? url;
    if (thumbs is List) {
      for (final entry in thumbs) {
        if (entry is Map && '${entry['style']}'.toLowerCase() == 'large') {
          url = '${entry['url'] ?? ''}';
          break;
        }
      }
      if (url == null || url.isEmpty) {
        for (final entry in thumbs) {
          if (entry is Map && '${entry['url'] ?? ''}'.isNotEmpty) {
            url = '${entry['url']}';
            break;
          }
        }
      }
    }
    if (url == null || !url.startsWith('https://')) {
      for (final key in [
        'bigthumbnailURL',
        'midthumbnailURL',
        'thumbnailURL',
      ]) {
        final value = '${item[key] ?? ''}';
        if (value.startsWith('https://')) {
          url = value;
          break;
        }
      }
    }
    return ShareFile(
      fid: '${item['fileId'] ?? ''}',
      name: '${item['name'] ?? ''}',
      size: _int(item['size']),
      isDir: '${item['type'] ?? ''}' == 'folder',
      fidToken: '${item['fileId'] ?? ''}',
      updatedAt: '${item['updatedAt'] ?? ''}',
      parentFid: parent,
      thumbnail: url != null && url.startsWith('https://')
          ? FileThumbnail(
              url: url,
              headers: {'User-Agent': pcUa, 'Referer': 'https://yun.139.com/'},
            )
          : null,
    );
  }

  Future<String> createDir({
    required String parentFileId,
    required String name,
    required String cookie,
  }) async {
    final authorization = _authorization(cookie);
    if (authorization == null) {
      throw const C139Exception('缺少 139 authorization');
    }
    final json = await _cloudPost(
      fileCreateUrl,
      jsonEncode({
        'parentFileId': parentFileId,
        'name': name,
        'description': '',
        'type': 'folder',
        'fileRenameMode': 'force_rename',
      }),
      authorization,
    );
    _checkCloud(json, '创建文件夹失败');
    final data = json['data'];
    final id = data is Map ? '${data['fileId'] ?? ''}' : '';
    if (id.isEmpty) throw const C139Exception('未返回新文件夹 ID');
    return id;
  }

  // ---------- 上传 ----------

  /// 139 分片大小：普通文件 100 MiB，超过 30 GiB 用 512 MiB。
  static int uploadPartSize(int size) =>
      size > 30 * 1024 * 1024 * 1024 ? 512 * 1024 * 1024 : 100 * 1024 * 1024;

  static int uploadPartCount(int size) {
    final partSize = uploadPartSize(size);
    return max(1, (size + partSize - 1) ~/ partSize);
  }

  /// 个人盘上传：SHA-256 秒传检查 → 分批取上传地址 → 分片 PUT → 合并。
  Future<String> upload({
    required UploadIo io,
    required String parentFileId,
    required String cookie,
  }) async {
    final authorization = _authorization(cookie);
    if (authorization == null) {
      throw const C139Exception('登录态缺少 authorization，请重新登录');
    }
    final source = io.source;
    final size = source.size;
    io.progress(UploadPhase.preparing, 0);
    final contentHash = await io.digest('SHA-256');
    final partSize = uploadPartSize(size);
    final count = uploadPartCount(size);
    final parts = List<Map<String, Object>>.generate(count, (index) {
      final offset = index * partSize;
      return {
        'partNumber': index + 1,
        'partSize': min(size - offset, partSize),
        'parallelHashCtx': {'partOffset': offset},
      };
    });

    final created = await _cloudPost(
      fileUploadCreateUrl,
      jsonEncode({
        'contentHash': contentHash,
        'contentHashAlgorithm': 'SHA256',
        'contentType': 'application/octet-stream',
        'parallelUpload': false,
        'partInfos': parts.take(100).toList(),
        'size': size,
        'parentFileId': parentFileId,
        'name': source.name,
        'type': 'file',
        'fileRenameMode': 'auto_rename',
      }),
      authorization,
    );
    _checkCloud(created, '创建上传任务失败');
    final data = created['data'];
    if (data is! Map<String, dynamic>) {
      throw const C139Exception('移动云盘未返回上传任务');
    }
    final fileId = '${data['fileId'] ?? ''}';
    if (data['exist'] == true) {
      throw const C139Exception('移动云盘已有同名文件，请重新命名后上传');
    }
    if (fileId.isEmpty) {
      throw const C139Exception('移动云盘未创建上传任务');
    }
    if (data['rapidUpload'] == true) {
      io.progress(UploadPhase.finishing, size);
      return fileId;
    }
    final uploadId = '${data['uploadId'] ?? ''}';
    if (uploadId.isEmpty) {
      throw const C139Exception('移动云盘未返回上传标识');
    }

    var first = 0;
    while (first < count) {
      Map<String, dynamic> batch;
      if (first == 0) {
        batch = data;
      } else {
        final json = await _cloudPost(
          fileUploadUrl,
          jsonEncode({
            'fileId': fileId,
            'uploadId': uploadId,
            'partInfos': parts.skip(first).take(100).toList(),
          }),
          authorization,
        );
        _checkCloud(json, '获取上传地址失败');
        final batchData = json['data'];
        if (batchData is! Map<String, dynamic>) {
          throw const C139Exception('移动云盘未返回上传地址');
        }
        batch = batchData;
      }
      final addresses = batch['partInfos'];
      if (addresses is! List || addresses.length != min(100, count - first)) {
        throw const C139Exception('移动云盘未返回完整上传分段');
      }
      for (var i = 0; i < addresses.length; i++) {
        final address = addresses[i];
        if (address is! Map) continue;
        final index = _int(address['partNumber']) - 1;
        if (index != first + i) {
          throw const C139Exception('移动云盘上传分段序号无效');
        }
        final uploadUrl = '${address['uploadUrl'] ?? ''}';
        if (uploadUrl.isEmpty) {
          throw const C139Exception('移动云盘未返回上传地址');
        }
        final start = index * partSize;
        final end = min(size, start + partSize);
        final response = await _sendC139Part(
          uploadUrl,
          io,
          start,
          end,
          retries: 1,
        );
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw C139Exception('文件上传失败（HTTP ${response.statusCode}）');
        }
      }
      first += addresses.length;
    }

    io.progress(UploadPhase.finishing, size);
    final completed = await _cloudPost(
      fileUploadCompleteUrl,
      jsonEncode({
        'contentHash': contentHash,
        'contentHashAlgorithm': 'SHA256',
        'fileId': fileId,
        'uploadId': uploadId,
      }),
      authorization,
    );
    _checkCloud(completed, '合并上传分段失败');
    return fileId;
  }

  Future<UploadHttpResponse> _sendC139Part(
    String url,
    UploadIo io,
    int start,
    int end, {
    required int retries,
  }) async {
    var attempt = 0;
    while (true) {
      io.cancelToken.throwIfCancelled();
      try {
        return await const UploadHttp().send(
          method: 'PUT',
          url: url,
          headers: const {
            'Content-Type': 'application/octet-stream',
            'Origin': 'https://yun.139.com',
            'Referer': 'https://yun.139.com/',
          },
          body: io.open(start: start, end: end),
          contentLength: end - start,
          cancelToken: io.cancelToken,
          onSent: (sent) => io.progress(UploadPhase.uploading, start + sent),
        );
      } catch (error) {
        final retryable = error is UploadException || error is IOException;
        if (!retryable || io.cancelToken.isCancelled || attempt >= retries) {
          rethrow;
        }
        attempt++;
        await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
      }
    }
  }

  Future<void> renameFile({
    required String fileId,
    required String newName,
    required String cookie,
  }) async {
    final authorization = _authorization(cookie);
    if (authorization == null) {
      throw const C139Exception('缺少 139 authorization');
    }
    final json = await _cloudPost(
      fileUpdateUrl,
      jsonEncode({'fileId': fileId, 'name': newName, 'description': ''}),
      authorization,
    );
    _checkCloud(json, '重命名失败');
  }

  Future<void> moveFiles({
    required List<String> fileIds,
    required String toParentFileId,
    required String cookie,
  }) async {
    final authorization = _authorization(cookie);
    if (authorization == null) {
      throw const C139Exception('缺少 139 authorization');
    }
    final json = await _cloudPost(
      batchMoveUrl,
      jsonEncode({'fileIds': fileIds, 'toParentFileId': toParentFileId}),
      authorization,
    );
    _checkCloud(json, '移动失败');
  }

  Future<void> deleteFiles({
    required List<String> fileIds,
    required String cookie,
  }) async {
    final authorization = _authorization(cookie);
    if (authorization == null) {
      throw const C139Exception('缺少 139 authorization');
    }
    final json = await _cloudPost(
      batchTrashUrl,
      jsonEncode({'fileIds': fileIds}),
      authorization,
    );
    _checkCloud(json, '删除失败');
  }

  Future<DownloadLink> getDownloadUrl({
    required String fileId,
    required String cookie,
  }) async {
    final authorization = _authorization(cookie);
    if (authorization == null) {
      throw const C139Exception('缺少 139 authorization');
    }
    final json = await _cloudPost(
      downloadUrl,
      jsonEncode({'fileId': fileId}),
      authorization,
    );
    _checkCloud(json, '获取下载直链失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const C139Exception('未返回下载信息');
    }
    final url = '${data['url'] ?? ''}';
    if (url.isEmpty) throw const C139Exception('未返回下载地址');
    return DownloadLink(
      fid: fileId,
      fileName: '${data['name'] ?? ''}',
      url: url,
      size: _int(data['size']),
      cookie: '',
    );
  }

  Future<ShareInfo> createShare({
    required List<ShareFile> files,
    required int? period,
    required String title,
    required String cookie,
  }) async {
    final authorization = _authorization(cookie);
    if (authorization == null) {
      throw const C139Exception('缺少 139 authorization');
    }
    final account =
        _accountFull(cookie) ?? _accountFromAuthorization(authorization);
    if (account == null || account.isEmpty) {
      throw const C139Exception('无法解析 139 账号');
    }
    final coIds = [
      for (final file in files)
        if (!file.isDir) file.fid,
    ];
    final caIds = [
      for (final file in files)
        if (file.isDir) file.fid,
    ];
    final req = {
      'getOutLinkReq': {
        'subLinkType': 0,
        'encrypt': 1,
        'coIDLst': coIds,
        'caIDLst': caIds,
        'pubType': 1,
        'dedicatedName': title,
        'periodUnit': 1,
        'period': ?period,
        'viewerLst': <String>[],
        'extInfo': {'isWatermark': 0, 'shareChannel': '3001'},
        'commonAccountInfo': {'account': account, 'accountType': 1},
      },
    };
    final json = await _cloudPost(
      outlinkCreateUrl,
      jsonEncode(req),
      authorization,
      cookie: cookie,
      needSkey: true,
    );
    if (json['success'] == false || '${json['code'] ?? ''}' != '0') {
      throw C139Exception('${json['message'] ?? '创建分享失败'}');
    }
    final data = json['data'];
    final res = data is Map ? data['getOutLinkRes'] : null;
    final set = res is Map ? res['getOutLinkResSet'] : null;
    final first = set is List && set.isNotEmpty ? set.first : null;
    final link = first is Map ? '${first['linkUrl'] ?? ''}' : '';
    if (link.isEmpty) throw const C139Exception('创建分享失败：未返回链接');
    return ShareInfo(
      shareUrl: link,
      passcode: first is Map ? '${first['passwd'] ?? ''}' : '',
      pwdId: first is Map ? '${first['linkID'] ?? ''}' : '',
      title: title,
      expiredType: switch (period) {
        null => 1,
        1 => 2,
        7 => 3,
        30 => 4,
        _ => 0,
      },
    );
  }

  Future<QuotaInfo> getQuota({required String cookie}) async {
    final authorization = _authorization(cookie);
    if (authorization == null) {
      throw const C139Exception('缺少 139 authorization');
    }
    final account = _accountFromAuthorization(authorization) ?? '';
    final json = await _cloudPost(
      quotaUrl,
      jsonEncode({
        'userDomainId': '',
        'commonAccountInfo': {'account': account, 'accountType': 1},
      }),
      authorization,
      cookie: cookie,
      needSkey: true,
    );
    _checkCloud(json, '获取空间信息失败');
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const C139Exception('未返回空间信息');
    }
    final total = _int(data['diskSize']) * 1024 * 1024;
    var used = 0;
    final list = data['quotaList'];
    if (list is List && list.isNotEmpty && list.first is Map) {
      used = _int((list.first as Map)['usedSize']) * 1024 * 1024;
    } else {
      used = total - _int(data['freeDiskSize']) * 1024 * 1024;
    }
    return QuotaInfo(used: used, total: total);
  }

  void dispose() => _dio.close(force: true);

  // ---------- 加密 / 签名 / 请求 ----------

  Future<Map<String, dynamic>> _sharePostAnonymous(
    String url,
    String plainBody,
  ) async {
    final response = await _dio.postUri(
      Uri.parse(url),
      data: AesEcb.encryptCbcBase64(plainBody, shareAesKey),
      options: Options(
        headers: {
          'hcy-cool-flag': '1',
          'x-deviceinfo': deviceInfo,
          'x-huawei-channelsrc': channel,
          'x-mm-source': mmSource,
          'Content-Type': 'application/json;charset=UTF-8',
          'User-Agent': mobileUa,
          'Origin': 'https://yun.139.com',
          'Referer': 'https://yun.139.com/',
          'Accept': 'application/json, text/plain, */*',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    return _decodeShareBody(response);
  }

  Future<Map<String, dynamic>> _sharePostEncrypted(
    String url,
    String plainBody,
    String authorization,
  ) async {
    final response = await _dio.postUri(
      Uri.parse(url),
      data: AesEcb.encryptCbcBase64(plainBody, shareAesKey),
      options: Options(
        headers: {
          'Authorization': authorization,
          'hcy-cool-flag': '1',
          'x-deviceinfo': deviceInfo,
          'x-huawei-channelsrc': channel,
          'x-mm-source': mmSource,
          'mcloud-sign': _signHeader(plainBody),
          'Content-Type': 'application/json;charset=UTF-8',
          'User-Agent': mobileUa,
          'Origin': 'https://yun.139.com',
          'Referer': 'https://yun.139.com/',
          'Accept': 'application/json, text/plain, */*',
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    return _decodeShareBody(response);
  }

  Map<String, dynamic> _decodeShareBody(Response<dynamic> response) {
    final text = '${response.data ?? ''}';
    if (text.isEmpty) throw const C139Exception('响应为空');
    try {
      return jsonDecode(AesEcb.decryptCbcBase64(text, shareAesKey))
          as Map<String, dynamic>;
    } catch (_) {
      try {
        return jsonDecode(text) as Map<String, dynamic>;
      } catch (_) {
        throw C139Exception('响应解析失败（HTTP ${response.statusCode}）');
      }
    }
  }

  bool _shareOk(Map<String, dynamic> json) {
    final code = '${json['resultCode'] ?? ''}';
    return (code.isEmpty || code == '0') && json['success'] != false;
  }

  Future<Map<String, dynamic>> _cloudPost(
    String url,
    String plainBody,
    String authorization, {
    String? cookie,
    bool needSkey = false,
  }) async {
    final headers = <String, String>{
      'Authorization': authorization,
      'mcloud-sign': _signHeader(plainBody),
      'x-yun-channel-source': '10000034',
      'x-yun-app-channel': '10000034',
      'x-huawei-channelSrc': '10000034',
      'mcloud-version': '7.17.9',
      'mcloud-client': '10701',
      'mcloud-channel': '1000101',
      'mcloud-route': '001',
      'x-yun-module-type': '100',
      'x-yun-api-version': 'v1',
      'x-yun-svc-type': '1',
      'x-SvcType': '1',
      'caller': 'web',
      'x-inner-ntwk': '2',
      'CMS-DEVICE': 'default',
      'x-m4c-src': '10002',
      'x-m4c-caller': 'PC',
      'X-Deviceinfo': '||9|7.17.9|chrome|116.0.0.0|2cdaf7ada9e353c70eba99092e177991||windows 10||zh-CN|||',
      'x-yun-client-info': '||9|7.17.9|chrome|116.0.0.0|2cdaf7ada9e353c70eba99092e177991||windows 10||zh-CN|||dW5kZWZpbmVk||',
      'INNER-HCY-ROUTER-HTTPS': '1',
      'Sec-Fetch-Site': 'same-site',
      'Sec-Fetch-Mode': 'cors',
      'Sec-Fetch-Dest': 'empty',
      'X-Requested-With': 'mark.via',
      'Content-Type': 'application/json;charset=UTF-8',
      'User-Agent': pcUa,
      'Origin': 'https://yun.139.com',
      'Referer': 'https://yun.139.com/',
      'Accept': 'application/json, text/plain, */*',
    };
    if (cookie != null) {
      headers['Cookie'] = cookie;
      if (needSkey) {
        final skey = _cookieValue(cookie, 'skey');
        if (skey != null && skey.isNotEmpty) headers['mcloud-skey'] = skey;
      }
    }
    final response = await _dio.postUri(
      Uri.parse(url),
      data: plainBody,
      options: Options(
        headers: headers,
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    final text = '${response.data ?? ''}';
    if (text.isEmpty) throw C139Exception('响应为空（HTTP ${response.statusCode}）');
    try {
      return jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      throw C139Exception('响应解析失败（HTTP ${response.statusCode}）');
    }
  }

  void _checkCloud(Map<String, dynamic> json, String fallback) {
    final code = '${json['code'] ?? ''}';
    if (json['success'] != false && (code == '0000' || code == '0')) return;
    final msg = '${json['message'] ?? ''}';
    throw C139Exception(
      '${msg.isEmpty ? fallback : msg}${code.isEmpty ? '' : '（$code）'}',
    );
  }

  String _signHeader(String plainBody) {
    final ts = _formatTime(DateTime.now());
    final rand = List.generate(
      16,
      (_) =>
          'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'[_random
              .nextInt(62)],
    ).join();
    return '$ts,$rand,${_calSign(plainBody, ts, rand)}';
  }

  String _calSign(String body, String ts, String rand) {
    final encoded = _encodeUriComponent(body);
    final sorted = encoded.split('')..sort();
    final b64 = base64.encode(utf8.encode(sorted.join()));
    final res = '${_md5(b64)}${_md5('$ts:$rand')}';
    return _md5(res).toUpperCase();
  }

  String _encodeUriComponent(String value) {
    var encoded = Uri.encodeComponent(value);
    encoded = encoded.replaceAll('+', '%20');
    encoded = encoded.replaceAll('%21', '!');
    encoded = encoded.replaceAll('%27', "'");
    encoded = encoded.replaceAll('%28', '(');
    encoded = encoded.replaceAll('%29', ')');
    encoded = encoded.replaceAll('%2A', '*');
    return encoded;
  }

  static String _md5(String value) =>
      md5.convert(utf8.encode(value)).toString();

  static String _formatTime(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  String? _authorization(String cookie) {
    for (final part in cookie.split(';')) {
      final value = part.trim();
      if (value.startsWith('authorization=')) {
        final auth = value.substring('authorization='.length);
        if (auth.isNotEmpty) return auth;
      }
    }
    return null;
  }

  String? _accountFromAuthorization(String authorization) {
    try {
      final encoded = authorization.replaceFirst('Basic', '').trim();
      final decoded = utf8.decode(base64.decode(encoded));
      final parts = decoded.split(':');
      return parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null;
    } catch (_) {
      return null;
    }
  }

  String? _accountFull(String cookie) {
    for (final part in cookie.split(';')) {
      final value = part.trim();
      if (value.startsWith('ORCHES-I-ACCOUNT-ENCRYPT=')) {
        try {
          final decoded = utf8.decode(
            base64.decode(value.substring('ORCHES-I-ACCOUNT-ENCRYPT='.length)),
          );
          if (decoded.isNotEmpty) return decoded;
        } catch (_) {
          // 继续后面的来源
        }
      }
    }
    final auth = _authorization(cookie);
    if (auth != null) {
      final fromAuth = _accountFromAuthorization(auth);
      if (fromAuth != null && fromAuth.isNotEmpty) return fromAuth;
    }
    return _cookieValue(cookie, 'Login_UserNumber');
  }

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
}

class C139Exception implements Exception {
  const C139Exception(this.message);

  final String message;

  @override
  String toString() => message;
}
