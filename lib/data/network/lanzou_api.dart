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
import 'http_client.dart';
import 'quark_models.dart';

/// 蓝奏云接口异常（文案与 Android 版 `strings_err_api2.xml` 一致）。
class LanzouException implements Exception {
  const LanzouException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LanzouLoginParams {
  const LanzouLoginParams(this.uid, this.vei);

  final String uid;
  final String vei;
}

class LanzouFolderParams {
  const LanzouFolderParams(this.lx, this.fid, this.t, this.k);

  final String lx;
  final String fid;
  final String t;
  final String k;
}

class LanzouSharePage {
  const LanzouSharePage({
    required this.shareUrl,
    required this.baseUrl,
    required this.title,
    required this.isFolder,
    required this.needsPwd,
    required this.html,
    this.iframeUrl,
    this.fileId,
    this.folderParams,
    this.singleFile,
  });

  final String shareUrl;
  final String baseUrl;
  final String title;
  final bool isFolder;
  final bool needsPwd;
  final String html;
  final String? iframeUrl;
  final String? fileId;
  final LanzouFolderParams? folderParams;
  final ShareFile? singleFile;
}

/// 蓝奏云原生账号密码登录（对齐 Android 版 `LanzouApi.login`）。
///
/// 流程：
/// 1. POST `accounts.woozooo.com/accounts.php`（表单 task=uselogin / username / password / ref）；
///    若返回 JS 人机校验页（`arg1` + acw_sc__v2）则本地计算 Cookie 后重试（最多 4 次）；
/// 2. 成功响应 `{zt:"1", msgs:<中转鉴权 URL>}` → GET msgs（带 Cookie、跟随跳转）下发登录 Cookie；
/// 3. 返回 `ylogin=..; ylogins=..; uag=..; phpdisk_info=..` 形式的 Cookie 串。
class LanzouApi {
  LanzouApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;

  static const String webUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const String accountsUrl = 'https://accounts.woozooo.com/accounts.php';
  static const String accountsOrigin = 'https://accounts.woozooo.com';
  static const String mydiskUrl = 'https://pc.woozooo.com/mydisk.php';
  static const String mydiskFilesUrl =
      'https://pc.woozooo.com/mydisk.php?item=files&action=index';
  static const String loginRef = 'pc.woozooo.com';
  static const String douploadUrl = 'https://pc.woozooo.com/doupload.php';
  static const String origin = 'https://pc.woozooo.com';
  static const String downloadCookie = 'down_ip=1';
  static const String folderPrefix = 'd:';
  static const String filePrefix = 'f:';
  static const String rootFolderId = '-1';
  static const String html5upUrl = 'https://pc.woozooo.com/html5up.php';

  /// 按 host 记录 Cookie（与原版 OkHttp CookieJar 的 key 规则一致）
  final Map<String, Map<String, String>> _jar = {};

  /// 账号密码登录，返回 Cookie 串。
  Future<String> login({
    required String account,
    required String password,
  }) async {
    final name = account.trim();
    if (name.isEmpty || password.isEmpty) {
      throw const LanzouException('请输入蓝奏云账号和密码');
    }

    Future<String> postLogin() async {
      final response = await _send(
        'POST',
        Uri.parse(accountsUrl),
        form: {
          'task': 'uselogin',
          'username': name,
          'password': password,
          'ref': loginRef,
        },
        headers: {
          'User-Agent': webUa,
          'Origin': accountsOrigin,
          'Referer': '$accountsOrigin/accounts.php?action=login&ref=$loginRef',
          'X-Requested-With': 'XMLHttpRequest',
          'Accept': 'application/json, text/javascript, */*; q=0.01',
        },
      );
      return _text(response.data);
    }

    var body = await postLogin();
    var attempt = 0;
    while (attempt < 4 && body.contains('arg1=') && !body.contains('"zt"')) {
      final match = RegExp(r"""arg1\s*=\s*'([0-9A-Fa-f]{40})'""")
          .firstMatch(body);
      final arg1 = match?.group(1);
      if (arg1 == null) break;
      _setCookie('accounts.woozooo.com', 'acw_sc__v2', _acwScV2(arg1));
      body = await postLogin();
      attempt++;
    }

    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {
      json = null;
    }
    if (json == null) {
      throw const LanzouException('蓝奏云登录失败，请稍后重试');
    }
    if ('${json['zt'] ?? ''}' != '1') {
      final message = '${json['msgs'] ?? ''}'.trim();
      throw LanzouException(message.isEmpty ? '蓝奏云登录失败，请检查账号密码' : message);
    }

    final msgs = '${json['msgs'] ?? ''}'.trim();
    if (msgs.isNotEmpty) {
      // 中转鉴权：GET msgs 下发登录 Cookie（跟随跳转）
      await _send(
        'GET',
        Uri.parse(msgs),
        headers: {'User-Agent': webUa, 'Referer': '$accountsOrigin/'},
      );
      // 再访问一次文件页：获取/固定 PHPSESSID（vei 与该会话绑定）
      await _send(
        'GET',
        Uri.parse(mydiskFilesUrl),
        headers: {'User-Agent': webUa, 'Referer': mydiskUrl},
      );
    }

    final pc = _jar['pc.woozooo.com'] ?? const <String, String>{};
    final cookie = pc.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join('; ');
    if (!cookie.contains('ylogin') || !cookie.contains('phpdisk_info')) {
      throw const LanzouException('蓝奏云登录未获取到有效凭据，请重试');
    }
    return cookie;
  }

  // ---------------------------------------------------------------- 分享

  Future<LanzouSharePage> resolveShare(String shareUrl, String? pwd) async {
    final normalized = _normalizeShareUrl(shareUrl);
    final html = await _fetchFollowingLanzou(normalized);
    final uri = Uri.parse(normalized);
    final origin = '${uri.scheme}://${uri.host}';
    final title = _extractTitle(html);
    final needsPwd =
        html.contains('请输入密码') ||
        html.contains('id="pwbox"') ||
        html.contains('input_password') ||
        html.contains('密码不正确') ||
        html.contains('function down_p(');
    final isFolder =
        html.contains('filemoreajax') ||
        html.contains('class="filemore"') ||
        html.contains('file_more');
    final iframeRaw = RegExp(r'''<iframe[^>]+src=["']([^"']+)["']''')
        .firstMatch(html)
        ?.group(1);
    final iframe = iframeRaw == null ? null : _absolutize(origin, iframeRaw);
    final fileId =
        RegExp(r'''(?:ajaxm|ajaxfile)\.php\?file=(\d+)''')
            .firstMatch(html)
            ?.group(1) ??
        RegExp(r'''name=["']file["']\s+value=["'](\d+)["']''')
            .firstMatch(html)
            ?.group(1) ??
        RegExp(r'''file=(\d+)''').firstMatch(html)?.group(1);
    LanzouFolderParams? folderParams;
    if (isFolder) {
      final lx = _jsVar(html, 'lx');
      final fid = _jsVar(html, 'fid') ?? uri.path.split('/').last;
      final t = _jsVar(html, 't');
      final k = _jsVar(html, 'k');
      if (lx != null && t != null && k != null) {
        folderParams = LanzouFolderParams(lx, fid, t, k);
      }
    }
    final shareId = uri.path.split('/').where((e) => e.isNotEmpty).last;
    final sizeMatch = RegExp(
      r'(?:文件大小|大小)\s*[:：]\s*([\d.]+)\s*([KMGT]?)(?:i?B)?',
      caseSensitive: false,
    ).firstMatch(html);
    final displaySize = sizeMatch == null
        ? 0
        : _parseDisplaySize('${sizeMatch.group(1)} ${sizeMatch.group(2)}');
    final singleFile = isFolder
        ? null
        : ShareFile(
            fid: shareId,
            name: title,
            size: displaySize,
            isDir: false,
            fidToken: '',
            updatedAt: '',
          );
    return LanzouSharePage(
      shareUrl: normalized,
      baseUrl: origin,
      title: title.isEmpty ? '蓝奏分享' : title,
      isFolder: isFolder,
      needsPwd: needsPwd,
      html: html,
      iframeUrl: iframe,
      fileId: fileId,
      folderParams: folderParams,
      singleFile: singleFile,
    );
  }

  Future<List<ShareFile>> listShareFolder(
    LanzouSharePage page,
    String? pwd,
    String dirFid,
  ) async {
    final params = page.folderParams;
    if (params == null) throw const LanzouException('蓝奏分享分页参数缺失');
    final all = <ShareFile>[];
    final seen = <String>{};
    var pg = 1;
    var retries = 0;
    while (pg <= 500) {
      if (pg > 1 || retries > 0) {
        await Future<void>.delayed(
          Duration(milliseconds: retries > 0 ? 600 * (retries + 1) : 250),
        );
      }
      Map<String, dynamic>? json;
      try {
        json = await _formPost(
          '${page.baseUrl}/filemoreajax.php',
          {
            'lx': params.lx,
            'fid': params.fid,
            't': params.t,
            'k': params.k,
            'pwd': pwd ?? '',
            'pg': '$pg',
          },
          referer: page.shareUrl,
          origin: page.baseUrl,
        );
      } catch (_) {
        retries++;
        if (retries > 2) throw const LanzouException('蓝奏云请求过于频繁，请稍后再试');
        continue;
      }
      final zt = _int(json['zt']);
      if (zt == 4) {
        retries++;
        if (retries > 2) throw const LanzouException('蓝奏云请求过于频繁，请稍后再试');
        continue;
      }
      retries = 0;
      if (zt == 2) break;
      if (zt == 3) throw const LanzouException('蓝奏分享提取码错误');
      if (zt != 1) throw const LanzouException('蓝奏分享解析失败');
      final list = json['text'];
      if (list is! List || list.isEmpty) break;
      var added = 0;
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final reference = '${item['id'] ?? ''}';
        if (reference.isEmpty) continue;
        final id = reference.split('?').first;
        if (id.isEmpty || !seen.add(id)) continue;
        all.add(
          ShareFile(
            fid: id,
            name: _firstNonEmpty([
              '${item['name_all'] ?? ''}',
              '${item['name'] ?? ''}',
            ]),
            size: _parseDisplaySize('${item['size'] ?? ''}'),
            isDir: false,
            fidToken: reference.contains('?')
                ? '${page.baseUrl}/$reference'
                : '',
            updatedAt: '${item['time'] ?? ''}',
          ),
        );
        added++;
      }
      if (added == 0) throw const LanzouException('蓝奏分享分页异常');
      pg++;
    }
    return all;
  }

  Future<DownloadLink> getShareDownloadLink(
    LanzouSharePage page,
    ShareFile file,
    String? pwd,
  ) async {
    final origin = page.baseUrl;
    final memberUrl = file.fidToken.isNotEmpty ? file.fidToken : null;
    var referer = memberUrl ?? page.shareUrl;
    var html = memberUrl != null
        ? await _fetchFollowingLanzou(memberUrl)
        : page.html;
    final iframeRaw = RegExp(r'''<iframe[^>]+src=["']([^"']+)["']''')
        .firstMatch(html)
        ?.group(1);
    final iframeSrc = iframeRaw == null ? null : _absolutize(origin, iframeRaw);
    if (iframeSrc != null) {
      final iframeUri = Uri.tryParse(iframeSrc);
      final refererHost = Uri.tryParse(referer)?.host;
      if (iframeUri != null && iframeUri.host == refererHost) {
        html = await _fetchPage(iframeSrc, referer);
        referer = iframeSrc;
      } else if (iframeUri != null && iframeUri.host.isNotEmpty) {
        throw const LanzouException('蓝奏分享下载页异常，请换一个链接重试');
      }
    }
    final fileId =
        page.fileId ??
        RegExp(r'''(?:ajaxm|ajaxfile)\.php\?file=(\d+)''')
            .firstMatch(html)
            ?.group(1) ??
        RegExp(r'''file=(\d+)''').firstMatch(html)?.group(1);
    if (fileId == null) throw const LanzouException('蓝奏分享解析失败');
    final passwordRequired = page.needsPwd || html.contains('function down_p(');
    if (passwordRequired && (pwd == null || pwd.isEmpty)) {
      throw const LanzouException('请输入蓝奏分享提取码');
    }
    final withPwd = passwordRequired && pwd != null && pwd.isNotEmpty;
    final ajaxUrl = _resolveAjaxUrl(html, origin, fileId, withPwd);
    final dataObjects = _dataObjects(html);
    final downData = dataObjects.lastWhere(
      (entry) =>
          entry['action'] == 'downprocess' && (entry['sign'] ?? '').isNotEmpty,
      orElse: () => const {},
    );
    final sign = (downData['sign'] ?? '').isNotEmpty
        ? downData['sign']!
        : _jsVar(html, 'wp_sign') ??
              _jsVar(html, 'sign') ??
              _inputValue(html, 'sign');
    if (sign == null || sign.isEmpty) {
      throw const LanzouException('蓝奏分享缺少下载参数');
    }
    final fields = <String, String>{'action': 'downprocess', 'sign': sign};
    if (withPwd) {
      fields['p'] = pwd;
      fields['kd'] = '1';
    } else {
      final ajaxData = _jsVar(html, 'ajaxdata') ?? (downData['signs'] ?? '');
      final key = (downData['websignkey'] ?? '').isNotEmpty
          ? downData['websignkey']!
          : (ajaxData.isNotEmpty
                ? ajaxData
                : (_jsVar(html, 'websignkey') ??
                      _inputValue(html, 'websignkey') ??
                      ''));
      if (key.isEmpty) throw const LanzouException('蓝奏分享缺少下载参数');
      if (ajaxData.isNotEmpty) fields['signs'] = ajaxData;
      fields['websignkey'] = key;
      fields['websign'] = downData['websign'] ?? _jsVar(html, 'websign') ?? '';
      fields['kd'] = '1';
      fields['ves'] = '1';
    }
    final ajax = await _formPost(
      ajaxUrl,
      fields,
      referer: referer,
      origin: origin,
    );
    final zt = _int(ajax['zt']);
    if (zt != 1) {
      final info = '${ajax['inf'] ?? ''}';
      if (info.contains('密码') || info.contains('提取码')) {
        throw const LanzouException('蓝奏分享提取码错误');
      }
      if (info.contains('频繁') || info.contains('稍后')) {
        throw const LanzouException('蓝奏云请求过于频繁，请稍后再试');
      }
      throw const LanzouException('蓝奏分享解析失败，链接可能已失效');
    }
    final dom = '${ajax['dom'] ?? ''}';
    final rel = '${ajax['url'] ?? ''}';
    if (dom.isEmpty ||
        rel.isEmpty ||
        rel.startsWith('/') ||
        rel.contains('://')) {
      throw const LanzouException('蓝奏分享解析失败');
    }
    final domUri = Uri.tryParse(dom);
    if (domUri == null) throw const LanzouException('蓝奏分享解析失败');
    final jump = '${domUri.scheme}://${domUri.host}/file/$rel';
    final (finalUrl, size) = await _probeAndVerify(jump, origin);
    return DownloadLink(
      fid: file.fid,
      fileName: file.name.isEmpty ? '${ajax['inf'] ?? ''}' : file.name,
      url: finalUrl,
      size: size,
      cookie: '',
    );
  }

  // ---------------------------------------------------------------- 个人盘

  Future<LanzouLoginParams> fetchLoginParams(String cookie) async {
    final response = await _dio.getUri(
      Uri.parse(mydiskFilesUrl),
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': webUa,
          'Referer': mydiskUrl,
          'Origin': origin,
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    if ((response.statusCode ?? 0) < 200 || (response.statusCode ?? 0) >= 300) {
      throw const LanzouException('蓝奏云登录已失效，请重新登录');
    }
    final html = _text(response.data);
    final uid = RegExp(r'''uid['"]?\s*[=:]\s*['"]?(\d{1,20})''')
        .firstMatch(html)
        ?.group(1);
    final vei = RegExp(r'''vei['"]?\s*[=:]\s*['"]?([A-Za-z0-9_\-+/=]{1,256})''')
        .firstMatch(html)
        ?.group(1);
    if (uid == null || vei == null) {
      throw const LanzouException('蓝奏云登录已失效，请重新登录');
    }
    return LanzouLoginParams(uid, vei);
  }

  /// 上传文件（对齐 Android `LanzouApi.upload`）。
  ///
  /// 网页版 HTML5 上传：一个 `multipart/form-data` 请求，字段顺序与原版一致，
  /// 文件字节从 [UploadIo] 流式发送；返回的 fileId 带 `f:` 前缀。
  Future<String> upload({
    required UploadIo io,
    required UploadSource file,
    required String parentFolderId,
    required String cookie,
    required String uid,
    required String vei,
  }) async {
    io.progress(UploadPhase.preparing, 0);
    final boundary = UploadMultipart.boundary();
    final fields = <String, String>{
      'task': '1',
      'vie': '2',
      've': '2',
      'id': 'WU_FILE_0',
      'name': file.name,
      'folder_id_bb_n': parentFolderId.trim().isEmpty
          ? rootFolderId
          : parentFolderId,
    };
    final formIo = _multipartIo(io);
    final formFile = formIo.source;
    final total = UploadMultipart.length(
      boundary: boundary,
      fields: fields,
      file: formFile,
      fileField: 'upload_file',
    );
    final openLength = _multipartOpenLength(
      boundary: boundary,
      fields: fields,
      file: formFile,
      fileField: 'upload_file',
    );
    final response = await const UploadHttp().send(
      method: 'POST',
      url: '$html5upUrl?uid=$uid&vei=$vei',
      headers: {
        'Cookie': cookie,
        'User-Agent': webUa,
        'Referer': mydiskUrl,
        'Origin': origin,
        'Content-Type': 'multipart/form-data; boundary=$boundary',
      },
      body: UploadMultipart.stream(
        boundary: boundary,
        fields: fields,
        io: formIo,
        fileField: 'upload_file',
      ),
      contentLength: total,
      cancelToken: io.cancelToken,
      onSent: (sent) => io.progress(
        UploadPhase.uploading,
        max(0, min(file.size, sent - openLength)),
      ),
    );
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const UploadException('蓝奏登录已过期，请重新网页登录');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw UploadException('文件上传失败（HTTP ${response.statusCode}）');
    }
    io.progress(UploadPhase.finishing, file.size);
    final json = _uploadJson(response.text);
    if (json == null) {
      if (response.text.trimLeft().startsWith('<')) {
        throw const UploadException('蓝奏返回了验证页面，请先在官网完成验证后再上传');
      }
      throw const UploadException('蓝奏上传响应异常，请重试');
    }
    final zt = _uploadInt(json['zt'], -1);
    if (zt != 1) {
      final info = '${json['info'] ?? ''}'
          .replaceAll(RegExp(r'<[^>]*>'), '')
          .trim();
      if (zt == 4) {
        throw const UploadException('蓝奏请求频繁，请稍后重试');
      }
      if (zt == 9) {
        throw const UploadException('蓝奏登录已过期，请重新网页登录');
      }
      throw UploadException(
        '蓝奏上传失败（zt=$zt）'
        '${info.isNotEmpty ? '：$info' : '，请在官网检查文件类型与大小'}',
      );
    }
    final text = json['text'];
    var id = '';
    if (text is List && text.isNotEmpty && text.first is Map) {
      id = '${(text.first as Map)['id'] ?? ''}'.trim();
    }
    if (id.isEmpty) {
      throw const UploadException('蓝奏未返回上传文件信息');
    }
    return '$filePrefix$id';
  }

  static Map<String, dynamic>? _uploadJson(String raw) {
    if (raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // 落到下面
    }
    return null;
  }

  static int _uploadInt(Object? value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? fallback;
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

  Future<List<ShareFile>> listCloudFiles({
    required String cookie,
    required String uid,
    required String vei,
    required String folderId,
  }) async {
    final result = <ShareFile>[];
    final folderJson = await _doupload(cookie, uid, vei, {
      'task': '47',
      'folder_id': folderId,
    }, allowEnd: true);
    final folders = folderJson['text'];
    if (folders is List) {
      for (final item in folders) {
        if (item is! Map<String, dynamic>) continue;
        final id = _firstNonEmpty([
          '${item['fol_id'] ?? ''}',
          '${item['id'] ?? ''}',
        ]);
        if (id.isEmpty) continue;
        result.add(
          ShareFile(
            fid: '$folderPrefix$id',
            name: _firstNonEmpty([
              '${item['name'] ?? ''}',
              '${item['name_all'] ?? ''}',
            ]),
            size: 0,
            isDir: true,
            fidToken: '',
            updatedAt: '${item['time'] ?? ''}',
            parentFid: folderId,
          ),
        );
      }
    }
    final seen = <String>{};
    var pg = 1;
    while (pg <= 1000) {
      final json = await _doupload(cookie, uid, vei, {
        'task': '5',
        'folder_id': folderId,
        'pg': '$pg',
      }, allowEnd: true);
      final list = json['text'];
      if (list is! List || list.isEmpty) break;
      var added = 0;
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final id = '${item['id'] ?? ''}';
        if (id.isEmpty || !seen.add(id)) continue;
        result.add(
          ShareFile(
            fid: '$filePrefix$id',
            name: _firstNonEmpty([
              '${item['name_all'] ?? ''}',
              '${item['name'] ?? ''}',
            ]),
            size: _parseDisplaySize('${item['size'] ?? ''}'),
            isDir: false,
            fidToken: '',
            updatedAt: '${item['time'] ?? ''}',
            parentFid: folderId,
          ),
        );
        added++;
      }
      if (added == 0) throw const LanzouException('蓝奏云文件分页异常');
      pg++;
    }
    return result;
  }

  Future<String> createFolder({
    required String cookie,
    required String uid,
    required String vei,
    required String parentId,
    required String name,
  }) async {
    final json = await _doupload(cookie, uid, vei, {
      'task': '2',
      'parent_id': parentId,
      'folder_name': name,
      'folder_description': '',
    });
    final text = '${json['text'] ?? ''}';
    if (!RegExp(r'^\d+$').hasMatch(text)) {
      throw const LanzouException('蓝奏云未返回新文件夹信息');
    }
    return text;
  }

  Future<void> renameFolder({
    required String cookie,
    required String uid,
    required String vei,
    required String folderId,
    required String newName,
  }) => _doupload(cookie, uid, vei, {
    'task': '4',
    'folder_id': folderId,
    'folder_name': newName,
    'folder_description': '',
  });

  Future<void> renameFile({
    required String cookie,
    required String uid,
    required String vei,
    required String fileId,
    required String newName,
  }) => _doupload(cookie, uid, vei, {
    'task': '46',
    'file_id': fileId,
    'file_name': newName,
    'type': '2',
  });

  Future<void> moveFile({
    required String cookie,
    required String uid,
    required String vei,
    required String folderId,
    required String fileId,
  }) => _doupload(cookie, uid, vei, {
    'task': '20',
    'folder_id': folderId,
    'file_id': fileId,
  });

  Future<void> deleteFolder({
    required String cookie,
    required String uid,
    required String vei,
    required String folderId,
  }) => _doupload(cookie, uid, vei, {'task': '3', 'folder_id': folderId});

  Future<void> deleteFile({
    required String cookie,
    required String uid,
    required String vei,
    required String fileId,
  }) => _doupload(cookie, uid, vei, {'task': '6', 'file_id': fileId});

  Future<ShareInfo> createFileShare({
    required String cookie,
    required String uid,
    required String vei,
    required String fileId,
  }) async {
    final json = await _doupload(cookie, uid, vei, {
      'task': '22',
      'file_id': fileId,
    });
    return _shareInfoFrom(json);
  }

  Future<ShareInfo> createFolderShare({
    required String cookie,
    required String uid,
    required String vei,
    required String folderId,
  }) async {
    final json = await _doupload(cookie, uid, vei, {
      'task': '18',
      'file_id': folderId,
    });
    return _shareInfoFrom(json);
  }

  ShareInfo _shareInfoFrom(Map<String, dynamic> json) {
    final info = json['info'];
    if (info is! Map<String, dynamic>) {
      throw const LanzouException('蓝奏云未返回分享链接');
    }
    final raw = _firstNonEmpty([
      '${info['f_id'] ?? ''}',
      '${info['new_url'] ?? ''}',
    ]);
    if (raw.isEmpty) throw const LanzouException('蓝奏云未返回分享链接');
    final domain = '${info['is_newd'] ?? ''}';
    final base = domain.isEmpty
        ? 'https://pan.lanzoui.com'
        : (domain.contains('://') ? domain : 'https://$domain');
    final url = raw.contains('://')
        ? raw
        : '${Uri.parse(base).scheme}://${Uri.parse(base).host}/${raw.replaceFirst(RegExp(r'^/+'), '')}';
    return ShareInfo(
      shareUrl: url,
      passcode: '${info['pwd'] ?? ''}',
      pwdId: raw,
      title: '蓝奏云分享',
      expiredType: 0,
    );
  }

  Future<DownloadLink> getPersonalDownloadLink({
    required String cookie,
    required String uid,
    required String vei,
    required String fileId,
    required String fileName,
  }) async {
    final info = await createFileShare(
      cookie: cookie,
      uid: uid,
      vei: vei,
      fileId: fileId,
    );
    final page = await resolveShare(info.shareUrl, info.passcode);
    final file =
        page.singleFile ??
        ShareFile(
          fid: page.shareUrl,
          name: fileName,
          size: 0,
          isDir: false,
          fidToken: '',
          updatedAt: '',
        );
    return getShareDownloadLink(page, file, info.passcode);
  }

  // ---------------------------------------------------------------- 内部工具

  String _normalizeShareUrl(String url) {
    var value = url.trim();
    value = value.replaceFirst(
      RegExp(r'^http://', caseSensitive: false),
      'https://',
    );
    value = value.split('#').first;
    return value.replaceFirst(RegExp(r'/+$'), '');
  }

  bool _isLanzouHost(String host) => RegExp(
    r'^(?:[a-z0-9-]+\.)*(?:lanzou[a-z]?|lan[zs]o[ux]|lanzn)\.(?:com|net|org|cn)$',
    caseSensitive: false,
  ).hasMatch(host);

  String _absolutize(String base, String target) {
    if (target.startsWith('http://') || target.startsWith('https://')) {
      return target;
    }
    final uri = Uri.tryParse(base);
    if (uri == null) return target;
    final root = '${uri.scheme}://${uri.host}';
    if (target.startsWith('//')) return '${uri.scheme}:$target';
    if (target.startsWith('/')) return '$root$target';
    if (target.startsWith('?')) return '$root${uri.path}$target';
    return Uri.parse('$root/').resolve(target).toString();
  }

  String? _challengeCookie(String body) {
    final arg1 = RegExp(r"""\barg1\s*=\s*'([0-9A-Fa-f]{40})'""")
        .firstMatch(body)
        ?.group(1);
    return arg1 == null ? null : _acwScV2(arg1);
  }

  Future<String> _fetchFollowingLanzou(String url) async {
    var current = url;
    final challenged = <String>{};
    for (var hop = 0; hop < 8; hop++) {
      final uri = Uri.parse(current);
      final response = await _dio.getUri(
        uri,
        options: Options(
          headers: {
            'User-Agent': webUa,
            'Referer': current,
            if (_cookieHeader(uri.host).isNotEmpty)
              'Cookie': _cookieHeader(uri.host),
          },
          followRedirects: false,
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      );
      _storeCookies(uri.host, response.headers);
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final location = response.headers.value('location');
        if (location == null || location.isEmpty) {
          throw const LanzouException('蓝奏页面跳转次数过多，请重新解析');
        }
        final next = _absolutize(current, location);
        final nextHost = Uri.tryParse(next)?.host ?? '';
        if (!_isLanzouHost(nextHost)) {
          throw const LanzouException('蓝奏分享链接无效');
        }
        current = next;
        continue;
      }
      final body = _text(response.data);
      if (body.length > 2000000) {
        throw const LanzouException('蓝奏分享页面异常，请稍后重试');
      }
      final challenge = _challengeCookie(body);
      if (challenge != null) {
        if (!challenged.add(uri.host)) {
          throw const LanzouException('蓝奏云需要人机验证，请稍后重试');
        }
        _setCookie(uri.host, 'acw_sc__v2', challenge);
        continue;
      }
      if (body.contains('文件已取消') || body.contains('不存在')) {
        throw const LanzouException('蓝奏分享已取消或不存在');
      }
      if (body.contains('请求过于频繁') || body.contains('稍后再试')) {
        throw const LanzouException('蓝奏云请求过于频繁，请稍后再试');
      }
      return body;
    }
    throw const LanzouException('蓝奏页面跳转次数过多，请重新解析');
  }

  Future<String> _fetchPage(String url, String referer) async {
    final uri = Uri.parse(url);
    final response = await _dio.getUri(
      uri,
      options: Options(
        headers: {
          'User-Agent': webUa,
          'Referer': referer,
          if (_cookieHeader(uri.host).isNotEmpty)
            'Cookie': _cookieHeader(uri.host),
        },
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    _storeCookies(uri.host, response.headers);
    return _text(response.data);
  }

  Future<Map<String, dynamic>> _formPost(
    String url,
    Map<String, String> fields, {
    required String referer,
    required String origin,
  }) async {
    final uri = Uri.parse(url);
    final response = await _dio.postUri(
      uri,
      data: fields,
      options: Options(
        headers: {
          'User-Agent': webUa,
          'Referer': referer,
          'Origin': origin,
          'X-Requested-With': 'XMLHttpRequest',
          if (_cookieHeader(uri.host).isNotEmpty)
            'Cookie': _cookieHeader(uri.host),
        },
        contentType: Headers.formUrlEncodedContentType,
        followRedirects: false,
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    _storeCookies(uri.host, response.headers);
    final body = _text(response.data);
    if ((response.statusCode ?? 0) == 429) {
      throw const LanzouException('蓝奏云请求过于频繁，请稍后再试');
    }
    if (body.trimLeft().startsWith('<')) {
      throw const LanzouException('蓝奏云需要人机验证，请稍后重试');
    }
    try {
      final json = jsonDecode(body);
      if (json is Map<String, dynamic>) return json;
    } catch (_) {
      // 落到下面
    }
    throw LanzouException('蓝奏云接口解析失败（HTTP ${response.statusCode}）');
  }

  Future<(String, int)> _probeAndVerify(String jump, String shareOrigin) async {
    var url = jump;
    _setCookie(Uri.parse(jump).host, 'down_ip', '1');
    final challenged = <String>{};
    for (var hop = 0; hop < 8; hop++) {
      final uri = Uri.parse(url);
      final response = await _dio.headUri(
        uri,
        options: Options(
          headers: {
            'User-Agent': webUa,
            'Referer': '$shareOrigin/',
            if (_cookieHeader(uri.host).isNotEmpty)
              'Cookie': _cookieHeader(uri.host),
          },
          followRedirects: false,
          validateStatus: (_) => true,
        ),
      );
      _storeCookies(uri.host, response.headers);
      final status = response.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final location = response.headers.value('location');
        if (location == null || location.isEmpty) {
          throw const LanzouException('蓝奏下载地址不可用');
        }
        url = _absolutize(url, location);
        continue;
      }
      if (status == 403 || status == 404 || status == 410) {
        throw const LanzouException('蓝奏下载地址已失效');
      }
      if (status == 429) {
        throw const LanzouException('蓝奏云请求过于频繁，请稍后再试');
      }
      if (status == 200 || status == 206) {
        final contentType = response.headers.value('content-type') ?? '';
        var size =
            int.tryParse(response.headers.value('content-length') ?? '') ?? 0;
        final range = response.headers.value('content-range');
        if (range != null && range.contains('/')) {
          size = int.tryParse(range.split('/').last) ?? size;
        }
        if (contentType.contains('text/html')) {
          final body = await _fetchPage(url, '$shareOrigin/');
          final challenge = _challengeCookie(body);
          if (challenge != null) {
            if (!challenged.add(uri.host)) {
              throw const LanzouException('蓝奏云需要人机验证，请稍后重试');
            }
            _setCookie(uri.host, 'acw_sc__v2', challenge);
            continue;
          }
          if (body.contains('验证并下载')) {
            throw const LanzouException('该蓝奏文件需要在网页中验证后下载');
          }
          throw const LanzouException('蓝奏下载地址不可用');
        }
        return (url, size);
      }
      final range = await _dio.getUri(
        uri,
        options: Options(
          headers: {
            'User-Agent': webUa,
            'Referer': '$shareOrigin/',
            'Range': 'bytes=0-8191',
            if (_cookieHeader(uri.host).isNotEmpty)
              'Cookie': _cookieHeader(uri.host),
          },
          followRedirects: false,
          validateStatus: (_) => true,
          responseType: ResponseType.plain,
        ),
      );
      final contentRange = range.headers.value('content-range');
      if (contentRange != null && contentRange.contains('/')) {
        return (url, int.tryParse(contentRange.split('/').last) ?? 0);
      }
      throw const LanzouException('蓝奏下载地址不可用');
    }
    throw const LanzouException('蓝奏下载地址不可用');
  }

  Future<Map<String, dynamic>> _doupload(
    String cookie,
    String uid,
    String vei,
    Map<String, String> fields, {
    bool allowEnd = false,
  }) async {
    final response = await _dio.postUri(
      Uri.parse('$douploadUrl?uid=$uid&vei=${Uri.encodeQueryComponent(vei)}'),
      data: fields,
      options: Options(
        headers: {
          'Cookie': cookie,
          'User-Agent': webUa,
          'Referer': mydiskUrl,
          'Origin': origin,
          'X-Requested-With': 'XMLHttpRequest',
        },
        contentType: Headers.formUrlEncodedContentType,
        validateStatus: (_) => true,
        responseType: ResponseType.plain,
      ),
    );
    if ((response.statusCode ?? 0) == 401 ||
        (response.statusCode ?? 0) == 403) {
      throw const LanzouException('蓝奏云登录已过期，请重新登录');
    }
    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(_text(response.data));
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {
      json = null;
    }
    if (json == null) throw const LanzouException('蓝奏云操作失败');
    final zt = _int(json['zt']);
    if (zt == 1 || (zt == 2 && allowEnd)) return json;
    if (zt == 4) throw const LanzouException('蓝奏云请求过于频繁，请稍后再试');
    if (zt == 9) throw const LanzouException('蓝奏云登录已过期，请重新登录');
    throw LanzouException('蓝奏云操作失败（zt $zt）');
  }

  String _extractTitle(String html) {
    final title = RegExp(r'<title>([^<]*)</title>').firstMatch(html)?.group(1);
    if (title != null) {
      final clean = title.replaceAll(' - 蓝奏云', '').replaceAll('蓝奏云', '').trim();
      if (clean.isNotEmpty && !clean.contains('密码')) return clean;
    }
    final n = RegExp(r'''class=["']n["']>([^<]+)<''')
        .firstMatch(html)
        ?.group(1);
    if (n != null) return n.trim();
    final f = RegExp(r'''var\s+filename\s*=\s*['"]([^'"]+)['"]''')
        .firstMatch(html)
        ?.group(1);
    return f ?? '';
  }

  String? _jsVar(String html, String name) =>
      RegExp('''(?:var|let|const)\\s+$name\\s*=\\s*['"]([^'"]*)['"]''')
          .firstMatch(html)
          ?.group(1);

  String? _inputValue(String html, String name) =>
      RegExp('''<input[^>]*name=["']$name["'][^>]*value=["']([^"']*)["']''')
          .firstMatch(html)
          ?.group(1) ??
      RegExp('''<input[^>]*value=["']([^"']*)["'][^>]*name=["']$name["']''')
          .firstMatch(html)
          ?.group(1);

  String _resolveAjaxUrl(
    String html,
    String origin,
    String fileId,
    bool withPwd,
  ) {
    final fromScript = RegExp(
      '''['"]?url['"]?\\s*:\\s*['"]((?:\\./)?[^'"]*ajax(?:m|file)\\.php\\?file=\\d+[^'"]*)['"]''',
    ).firstMatch(html)?.group(1);
    final candidate = (fromScript != null && fromScript.isNotEmpty)
        ? _absolutize(origin, fromScript)
        : (_jsVar(html, 'domain1')?.contains('/ajax') == true
              ? _jsVar(html, 'domain1')
              : _jsVar(html, 'domain2')?.contains('/ajax') == true
              ? _jsVar(html, 'domain2')
              : RegExp(
                  r'''https?://[^'"\s]+/(?:ajaxm|ajaxfile)\.php\?file=\d+''',
                ).firstMatch(html)?.group(0));
    if (candidate != null && candidate.isNotEmpty) return candidate;
    return withPwd
        ? '$origin/ajaxfile.php?file=$fileId'
        : '$origin/ajaxm.php?file=$fileId';
  }

  List<Map<String, String>> _dataObjects(String html) =>
      RegExp(r'''\bdata\s*:\s*\{([^{}]*)\}''', dotAll: true)
          .allMatches(html)
          .map((match) => _jsProperties(match.group(1) ?? '', html))
          .toList();

  Map<String, String> _jsProperties(String source, String page) {
    final result = <String, String>{};
    final regex = RegExp(
      '''(?:['"]([A-Za-z_][\\w]*)['"]|([A-Za-z_][\\w]*))\\s*:\\s*('(?:\\\\.|[^'\\\\])*'|"(?:\\\\.|[^"\\\\])*"|[A-Za-z_][\\w]*|\\d+)''',
    );
    for (final match in regex.allMatches(source)) {
      final key = (match.group(1) ?? '').isNotEmpty
          ? match.group(1)!
          : (match.group(2) ?? '');
      final raw = match.group(3) ?? '';
      if (key.isEmpty || raw.isEmpty) continue;
      if (raw.startsWith("'") || raw.startsWith('"')) {
        result[key] = raw.substring(1, raw.length - 1);
      } else if (RegExp(r'^\d+$').hasMatch(raw)) {
        result[key] = raw;
      } else {
        final value = _jsVar(page, raw);
        if (value != null) result[key] = value;
      }
    }
    return result;
  }

  int _parseDisplaySize(String text) {
    final match = RegExp(
      r'([\d.]+)\s*([KMGT]?)',
      caseSensitive: false,
    ).firstMatch(text);
    if (match == null) return 0;
    final value = double.tryParse(match.group(1) ?? '') ?? 0;
    final factor = switch ((match.group(2) ?? '').toUpperCase()) {
      'K' => 1024,
      'M' => 1024 * 1024,
      'G' => 1024 * 1024 * 1024,
      'T' => 1024 * 1024 * 1024 * 1024,
      _ => 1,
    };
    return (value * factor).toInt();
  }

  static String _firstNonEmpty(List<String> values) {
    for (final value in values) {
      if (value.trim().isNotEmpty) return value.trim();
    }
    return '';
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }

  /// 发请求 + 手动跟随跳转，途中把每个响应的 Set-Cookie 收进 Cookie 罐。
  ///
  /// 用 `followRedirects: false` 是因为 Dio 跟随跳转后只暴露最后一跳的响应头，
  /// 拿不到中转鉴权那一跳下发的登录 Cookie。
  Future<Response<dynamic>> _send(
    String method,
    Uri url, {
    Map<String, String>? headers,
    Map<String, String>? form,
    int maxRedirects = 10,
  }) async {
    var current = url;
    var currentMethod = method;
    Map<String, String>? currentForm = form;
    for (var hop = 0; hop <= maxRedirects; hop++) {
      final requestHeaders = <String, String>{
        ...?headers,
        if (_cookieHeader(current.host).isNotEmpty)
          'Cookie': _cookieHeader(current.host),
      };
      final Response<dynamic> response;
      try {
        response = await _dio.request<dynamic>(
          current.toString(),
          data: currentForm,
          options: Options(
            method: currentMethod,
            headers: requestHeaders,
            contentType: currentMethod == 'POST'
                ? Headers.formUrlEncodedContentType
                : null,
            responseType: ResponseType.plain,
            followRedirects: false,
            validateStatus: (_) => true,
          ),
        );
      } on DioException catch (error) {
        throw LanzouException(error.message ?? '网络请求失败');
      }

      _storeCookies(current.host, response.headers);

      final status = response.statusCode ?? 0;
      final location = response.headers.value('location');
      final isRedirect =
          status == 301 ||
          status == 302 ||
          status == 303 ||
          status == 307 ||
          status == 308;
      if (!isRedirect || location == null || location.isEmpty) {
        return response;
      }
      current = current.resolve(location);
      // 301/302/303 的 POST 按浏览器行为降级为 GET
      if (currentMethod == 'POST' && status != 307 && status != 308) {
        currentMethod = 'GET';
        currentForm = null;
      }
    }
    throw const LanzouException('蓝奏页面跳转次数过多，请重新解析');
  }

  void _storeCookies(String host, Headers headers) {
    final values = headers.map['set-cookie'];
    if (values == null) return;
    for (final raw in values) {
      for (final part in raw.split(',')) {
        final pair = part.split(';').first.trim();
        final index = pair.indexOf('=');
        if (index <= 0) continue;
        final name = pair.substring(0, index).trim();
        final value = pair.substring(index + 1).trim();
        final lower = name.toLowerCase();
        if (lower == 'expires' || lower == 'path' || lower == 'domain') {
          continue;
        }
        _setCookie(host, name, value);
      }
    }
  }

  void _setCookie(String host, String name, String value) {
    _jar.putIfAbsent(host, () => {})[name] = value;
  }

  String _cookieHeader(String host) {
    final cookies = _jar[host];
    if (cookies == null || cookies.isEmpty) return '';
    return cookies.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join('; ');
  }

  static String _text(Object? data) {
    if (data is String) return data;
    if (data == null) return '';
    return jsonEncode(data);
  }

  /// 计算 JS 人机校验 Cookie `acw_sc__v2`（固定公开变换，仅字符串运算、不执行页面脚本）。
  static String _acwScV2(String arg1) {
    const positions = [
      15,
      35,
      29,
      24,
      33,
      16,
      1,
      38,
      10,
      9,
      19,
      31,
      40,
      27,
      22,
      23,
      25,
      13,
      6,
      11,
      39,
      18,
      20,
      8,
      14,
      21,
      32,
      26,
      2,
      30,
      7,
      4,
      17,
      5,
      3,
      28,
      34,
      37,
      12,
      36,
    ];
    const mask = '3000176000856006061501533003690027800375';
    final chars = List.filled(positions.length, '');
    for (var x = 0; x < arg1.length; x++) {
      for (var z = 0; z < positions.length; z++) {
        if (positions[z] == x + 1) chars[z] = arg1[x];
      }
    }
    final u = chars.join();
    final buffer = StringBuffer();
    for (var i = 0; i + 2 <= u.length && i + 2 <= mask.length; i += 2) {
      final a = int.parse(u.substring(i, i + 2), radix: 16);
      final b = int.parse(mask.substring(i, i + 2), radix: 16);
      buffer.write((a ^ b).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
