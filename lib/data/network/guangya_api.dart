/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' show Hmac, sha1;
import 'package:dio/dio.dart';

import '../upload/upload_http.dart';
import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'http_client.dart';
import 'quark_models.dart';

/// 光鸭账号接口异常。
class GuangYaException implements Exception {
  const GuangYaException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 短信验证码挑战（发码成功后返回）。
/// 分享者未开启免登录下载（业务码 207）。
class GuangYaShareRestrictedException implements Exception {
  const GuangYaShareRestrictedException();

  @override
  String toString() => '分享者未开启免登录下载，请登录后转存';
}

class GuangYaSmsChallenge {
  const GuangYaSmsChallenge({
    required this.verificationId,
    required this.isUser,
    required this.expiresIn,
  });

  final String verificationId;
  final bool isUser;
  final int expiresIn;
}

/// 人机验证初始化结果。
class _CaptchaInit {
  const _CaptchaInit({this.token, this.url});

  final String? token;

  /// 非空表示必须走网页人机验证，应用内无法完成
  final String? url;
}

class _CaptchaRequired implements Exception {
  const _CaptchaRequired();
}

/// 光鸭云盘账号接口，逐函数对齐 Android 版 GuangYaApi。
///
/// 支持两条登录路径：
/// - 账号密码：initCaptcha → /v1/auth/signin
/// - 短信验证码：initCaptcha → /v1/auth/verification（发码）→ /v1/auth/verification/verify
///   → 老用户 /v1/auth/signin、新用户 /v1/auth/signup
class GuangYaApi {
  GuangYaApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;
  final Random _random = Random.secure();
  late final String _publicDeviceId = _hex32();

  /// 业务 API 的 did（由 provider 按当前账号注入；为空时用匿名兜底）。
  String? businessDeviceId;

  /// 发码时用的设备，登录时沿用（原版 pendingSmsDevice 的等价物）
  String? _pendingDeviceId;
  String? _pendingDeviceSign;

  static const String clientId = 'aMe-8VSlkrbQXpUR';
  static const String accountBase = 'https://account.guangyapan.com';
  static const String webSite = 'https://www.guangyapan.com';
  static const String webUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static const String _verificationUrl = '$accountBase/v1/auth/verification';
  static const String _verificationVerifyUrl =
      '$accountBase/v1/auth/verification/verify';
  static const String _signInUrl = '$accountBase/v1/auth/signin';
  static const String _signUpUrl = '$accountBase/v1/auth/signup';
  static const String _captchaInitUrl = '$accountBase/v1/shield/captcha/init';
  static const String _userMeUrl = '$accountBase/v1/user/me';

  static const String _clientVersion = '0.0.1';
  static const String _sdkVersion = '9.1.3';
  static const String _protocolVersion = '301';
  static const String _deviceModel = 'chrome%2F131.0.0.0';
  static const String _deviceName = 'PC-Chrome';
  static const String _osVersion = 'Win32';
  static const String _platformVersion = '1';

  static const String _uploadTokenUrl =
      'https://api.guangyapan.com/nd.bizuserres.s/v1/get_res_center_token';
  static const String _uploadTaskInfoUrl =
      'https://api.guangyapan.com/nd.bizuserres.s/v1/file/get_info_by_task_id';
  static const Set<String> _uploadPendingCodes = {
    '145',
    '146',
    '147',
    '155',
    '163',
  };
  static const int _uploadMaxPolls = 180;
  static const int _uploadPollIntervalMs = 1000;
  static const int _ossPartSize = 8 * 1024 * 1024;

  String _hex32() =>
      List.generate(32, (_) => '0123456789abcdef'[_random.nextInt(16)]).join();

  /// 设备签名形如 `wdi10.<deviceId><32位随机>`
  String newDeviceSign(String deviceId) => 'wdi10.$deviceId${_hex32()}';

  /// 账号规范化：11 位手机号补 `+86 ` 前缀
  static String normalizeAccount(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return value;
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (value.startsWith('+86')) return '+86 ${digits.replaceFirst('86', '')}';
    if (value.length == 11 && RegExp(r'^\d+$').hasMatch(value)) {
      return '+86 $value';
    }
    return value;
  }

  /// 新用户注册昵称：前 3 位 + **** + 后 4 位
  static String smsName(String normalizedPhone) {
    final local = normalizedPhone
        .replaceAll(RegExp(r'\D'), '')
        .replaceFirst(RegExp(r'^86'), '');
    if (local.length >= 11) {
      return '${local.substring(0, 3)}****${local.substring(local.length - 4)}';
    }
    return '光鸭用户';
  }

  Map<String, dynamic> _metaFor(String account) {
    if (account.startsWith('+')) return {'phone_number': account};
    if (account.contains('@')) return {'email': account};
    return {'username': account};
  }

  Options _accountOptions(String deviceId, String deviceSign) {
    // X-Device-Id：取 deviceSign 中点号之后的 32 位，不足回退 deviceId
    final dot = deviceSign.indexOf('.');
    final fromSign = dot >= 0 ? deviceSign.substring(dot + 1) : '';
    final id = fromSign.length >= 32 ? fromSign.substring(0, 32) : deviceId;

    return Options(
      headers: {
        'X-Client-Id': clientId,
        'X-Client-Version': _clientVersion,
        'X-Device-Id': Uri.encodeComponent(id),
        'X-Device-Model': _deviceModel,
        'X-Device-Name': _deviceName,
        'X-Device-Sign': Uri.encodeComponent(deviceSign),
        'X-Os-Version': _osVersion,
        'X-Platform-Version': _platformVersion,
        'X-Protocol-Version': _protocolVersion,
        'X-Sdk-Version': _sdkVersion,
        'Accept': 'application/json, text/plain, */*',
        'Origin': webSite,
        'Referer': '$webSite/',
        'User-Agent': webUserAgent,
      },
    );
  }

  Future<_CaptchaInit> _initCaptcha(
    String deviceId,
    String deviceSign,
    Map<String, dynamic> meta,
    String action,
  ) async {
    final response = await _dio.postUri(
      Uri.parse(_captchaInitUrl),
      data: {
        'client_id': clientId,
        'action': action,
        'device_id': deviceId,
        'captcha_token': '',
        'meta': meta,
      },
      options: _accountOptions(deviceId, deviceSign),
    );
    final json = _asJson(response);
    final token = '${json['captcha_token'] ?? ''}';
    final url = '${json['url'] ?? ''}';
    return _CaptchaInit(
      token: token.isEmpty ? null : token,
      url: url.isEmpty ? null : url,
    );
  }

  // ---------------------------------------------------------------- 密码登录

  /// 账号密码登录（文档 §2.5）
  Future<Map<String, String>> signIn({
    required String account,
    required String password,
  }) async {
    final deviceId = _hex32();
    final deviceSign = newDeviceSign(deviceId);
    final normalized = normalizeAccount(account);
    final meta = _metaFor(normalized);

    var captcha = await _initCaptcha(
      deviceId,
      deviceSign,
      meta,
      'POST:/v1/auth/signin',
    );
    var attempt = 0;

    while (true) {
      final response = await _dio.postUri(
        Uri.parse(_signInUrl),
        data: {
          'client_id': clientId,
          'username': normalized,
          'password': password,
        },
        options: _withCaptchaHeader(
          _accountOptions(deviceId, deviceSign),
          captcha.token,
        ),
      );

      final json = _asJson(response);
      if (_isCaptchaError(json)) {
        if (attempt >= 2) {
          throw const GuangYaException('人机验证未通过，请稍后再试');
        }
        attempt++;
        captcha = await _initCaptcha(
          deviceId,
          deviceSign,
          meta,
          'POST:/v1/auth/signin',
        );
        continue;
      }

      _ensureAccountSuccess(json, '登录失败');
      final tokens = _parseTokens(json);

      return {
        'accessToken': tokens.$1,
        'refreshToken': tokens.$2,
        'deviceId': deviceId,
        'deviceSign': deviceSign,
        'account': normalized,
        'nickname':
            await _fetchNickname(tokens.$1, deviceId, deviceSign) ?? normalized,
      };
    }
  }

  // ---------------------------------------------------------------- 短信登录

  /// 发送短信验证码（文档 §2.6）
  Future<GuangYaSmsChallenge> sendSmsCode(String phoneNumber) async {
    final deviceId = _hex32();
    final deviceSign = newDeviceSign(deviceId);
    final meta = {'phone_number': phoneNumber};

    var captcha = await _initCaptcha(
      deviceId,
      deviceSign,
      meta,
      'POST:/v1/auth/verification',
    );
    if (captcha.url != null) {
      throw const GuangYaException('该操作需要在网页端完成人机验证，请稍后重试');
    }

    var attempt = 0;
    while (true) {
      try {
        final challenge = await _doSendSmsCode(
          phoneNumber,
          captcha.token,
          deviceId,
          deviceSign,
        );
        // 记住发码设备，登录时沿用（与原版 pendingSmsDevice 一致）
        _pendingDeviceId = deviceId;
        _pendingDeviceSign = deviceSign;
        return challenge;
      } on _CaptchaRequired {
        if (attempt >= 2) {
          throw const GuangYaException('人机验证未通过，无法发送验证码');
        }
        attempt++;
        captcha = await _initCaptcha(
          deviceId,
          deviceSign,
          meta,
          'POST:/v1/auth/verification',
        );
        if (captcha.url != null) {
          throw const GuangYaException('该操作需要在网页端完成人机验证，请稍后重试');
        }
      }
    }
  }

  Future<GuangYaSmsChallenge> _doSendSmsCode(
    String phoneNumber,
    String? captchaToken,
    String deviceId,
    String deviceSign,
  ) async {
    final response = await _dio.postUri(
      Uri.parse(_verificationUrl),
      data: {
        'client_id': clientId,
        'phone_number': phoneNumber,
        'target': 'ANY',
      },
      options: _withCaptchaHeader(
        _accountOptions(deviceId, deviceSign),
        // 始终带上该头（即使为空串）：服务端以"头是否存在"判定 no captcha
        captchaToken ?? '',
        alwaysSend: true,
      ),
    );

    final json = _asJson(response);
    if (_isCaptchaError(json)) throw const _CaptchaRequired();
    _ensureAccountSuccess(json, '发送验证码失败');

    final verificationId = _accountString(json, 'verification_id');
    if (verificationId.isEmpty) {
      throw const GuangYaException('发送太频繁，请稍后再试');
    }
    final expiresIn = _accountInt(json, 'expires_in', 600).clamp(1, 1800);
    return GuangYaSmsChallenge(
      verificationId: verificationId,
      isUser: _accountBoolean(json, 'is_user'),
      expiresIn: expiresIn,
    );
  }

  /// 校验短信验证码（文档 §2.7），返回 verification_token
  Future<String> verifySmsCode({
    required String verificationId,
    required String code,
    required String deviceId,
    required String deviceSign,
  }) async {
    if (!RegExp(r'^[0-9]{4,8}$').hasMatch(code)) {
      throw const GuangYaException('验证码格式不正确');
    }
    final response = await _dio.postUri(
      Uri.parse(_verificationVerifyUrl),
      data: {
        'client_id': clientId,
        'verification_id': verificationId,
        'verification_code': code,
      },
      options: _accountOptions(deviceId, deviceSign),
    );
    final json = _asJson(response);
    _ensureAccountSuccess(json, '验证码不正确');
    final token = _accountString(json, 'verification_token');
    if (token.isEmpty) throw const GuangYaException('验证码不正确');
    return token;
  }

  /// 短信登录 / 注册（文档 §2.8）
  Future<Map<String, String>> smsLogin({
    required String phoneNumber,
    required String verificationId,
    required String code,
    required bool isUser,
  }) async {
    final deviceId = _pendingDeviceId ?? _hex32();
    final deviceSign = _pendingDeviceSign ?? newDeviceSign(deviceId);
    final normalized = normalizeAccount(phoneNumber);

    final verificationToken = await verifySmsCode(
      verificationId: verificationId,
      code: code,
      deviceId: deviceId,
      deviceSign: deviceSign,
    );

    final uri = Uri.parse(isUser ? _signInUrl : _signUpUrl);
    final data = isUser
        ? {
            'client_id': clientId,
            'username': normalized,
            'verification_code': code,
            'verification_token': verificationToken,
          }
        : {
            'client_id': clientId,
            'phone_number': normalized,
            'name': smsName(normalized),
            'verification_code': code,
            'verification_token': verificationToken,
          };

    final response = await _dio.postUri(
      uri,
      data: data,
      options: _accountOptions(deviceId, deviceSign),
    );
    final json = _asJson(response);
    _ensureAccountSuccess(json, '验证码不正确');
    final tokens = _parseTokens(json);

    return {
      'accessToken': tokens.$1,
      'refreshToken': tokens.$2,
      'deviceId': deviceId,
      'deviceSign': deviceSign,
      'account': normalized,
      'nickname':
          await _fetchNickname(tokens.$1, deviceId, deviceSign) ?? normalized,
    };
  }

  // ---------------------------------------------------------------- 内部

  /// `GET /v1/user/me` 取昵称（失败不影响登录）
  Future<String?> _fetchNickname(
    String accessToken,
    String deviceId,
    String deviceSign,
  ) async {
    try {
      final options = _accountOptions(deviceId, deviceSign);
      final response = await _dio.getUri(
        Uri.parse(_userMeUrl),
        options: Options(
          headers: {
            ...?options.headers,
            'Authorization': 'Bearer $accessToken',
          },
        ),
      );
      final json = _asJson(response);
      if (!_isSuccess(json)) return null;
      for (final key in ['nickname', 'nick_name', 'name', 'username']) {
        final value = _accountString(json, key);
        if (value.isNotEmpty) return value;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Options _withCaptchaHeader(
    Options options,
    String? token, {
    bool alwaysSend = false,
  }) {
    if (token == null && !alwaysSend) return options;
    return Options(
      headers: {...?options.headers, 'X-Captcha-Token': token ?? ''},
    );
  }

  (String, String) _parseTokens(Map<String, dynamic> json) {
    final data = json['data'] is Map ? json['data'] as Map : json;
    final access = _firstNonBlank([
      '${data['access_token'] ?? ''}',
      '${data['accessToken'] ?? ''}',
    ]);
    if (access.isEmpty) throw const GuangYaException('登录失败：未获取到令牌');
    final refresh = _firstNonBlank([
      '${data['refresh_token'] ?? ''}',
      '${data['refreshToken'] ?? ''}',
    ]);
    return (access, refresh);
  }

  bool _isCaptchaError(Map<String, dynamic> json) {
    final code = '${json['code'] ?? ''}';
    final error = '${json['error'] ?? ''}';
    return code == 'captcha_required' ||
        error == 'captcha_required' ||
        code == 'captcha_invalid' ||
        error == 'captcha_invalid';
  }

  bool _isSuccess(Map<String, dynamic> json) {
    if (json['success'] == false) return false;
    if ('${json['error'] ?? ''}'.isNotEmpty) return false;
    final code = '${json['code'] ?? ''}';
    return code.isEmpty || code == '0';
  }

  Map<String, dynamic> _accountNode(Map<String, dynamic> json) =>
      json['data'] is Map
      ? Map<String, dynamic>.from(json['data'] as Map)
      : json;

  String _accountString(Map<String, dynamic> json, String key) {
    final node = _accountNode(json);
    final nested = '${node[key] ?? ''}';
    if (nested.isNotEmpty) return nested;
    return identical(node, json) ? '' : '${json[key] ?? ''}';
  }

  bool _accountBoolean(Map<String, dynamic> json, String key) {
    final node = _accountNode(json);
    final value = node[key] ?? json[key];
    if (value is bool) return value;
    if (value is num) return value != 0;
    return '$value'.toLowerCase() == 'true';
  }

  int _accountInt(Map<String, dynamic> json, String key, int fallback) {
    final node = _accountNode(json);
    return int.tryParse('${node[key] ?? ''}') ??
        int.tryParse('${json[key] ?? ''}') ??
        fallback;
  }

  /// 账号接口成功判定；失败时把验证码类错误映射成可读文案（文档 §10）
  void _ensureAccountSuccess(Map<String, dynamic> json, String fallback) {
    if (_isSuccess(json)) return;
    final code = _firstNonBlank([
      '${json['code'] ?? ''}',
      '${json['error'] ?? ''}',
    ]);
    final serverMessage = _firstNonBlank([
      '${json['msg'] ?? ''}',
      '${json['message'] ?? ''}',
      '${json['error_description'] ?? ''}',
    ]);
    final lowerCode = code.toLowerCase();
    final message = switch (true) {
      _
          when serverMessage.toLowerCase().contains('captcha') ||
              lowerCode.contains('captcha') =>
        '人机验证未通过，请稍后再试',
      _
          when lowerCode.contains('frequent') ||
              code == '429' ||
              serverMessage.contains('频繁') =>
        '操作太频繁，请稍后再试',
      _
          when lowerCode.contains('verification') ||
              lowerCode.contains('code') ||
              serverMessage.contains('验证码') =>
        '验证码不正确或已过期',
      _ => serverMessage.isNotEmpty ? serverMessage : fallback,
    };
    throw GuangYaException(message);
  }

  // ---------------------------------------------------------------- 业务 API（分享 / 个人盘）

  Map<String, String> _businessHeaders({
    String? deviceId,
    String? accessToken,
  }) {
    String hex(int n) =>
        List.generate(n, (_) => '0123456789abcdef'[_random.nextInt(16)]).join();
    final trace = '00-${hex(32)}-${hex(16)}-01';
    return {
      'Accept': 'application/json, text/plain, */*',
      'Content-Type': 'application/json',
      'User-Agent': webUserAgent,
      'Origin': webSite,
      'Referer': '$webSite/',
      'dt': '4',
      'traceparent': trace,
      'did': deviceId?.isNotEmpty == true
          ? deviceId!
          : (businessDeviceId?.isNotEmpty == true
                ? businessDeviceId!
                : _publicDeviceId),
      if ((accessToken ?? '').isNotEmpty)
        'Authorization': 'Bearer $accessToken',
    };
  }

  Future<Map<String, dynamic>> _postBusiness(
    String url,
    Map<String, dynamic> body, {
    String? deviceId,
    String? accessToken,
  }) async {
    final response = await _dio.postUri(
      Uri.parse(url),
      data: body,
      options: Options(
        headers: _businessHeaders(deviceId: deviceId, accessToken: accessToken),
      ),
    );
    return _asJson(response);
  }

  Map<String, dynamic>? _businessData(Map<String, dynamic> json) {
    final data = json['data'];
    if (data is Map<String, dynamic>) return data;
    return json;
  }

  void _checkBusiness(Map<String, dynamic> json, String fallback) {
    if (_isSuccess(json)) return;
    final code = '${json['code'] ?? ''}';
    final message = _firstNonBlank([
      '${json['msg'] ?? ''}',
      '${json['message'] ?? ''}',
      '${json['error_description'] ?? ''}',
    ]);
    final mapped = switch (code) {
      '209' => '分享提取码不正确',
      '200' || '201' || '202' => '分享已失效或不可访问',
      '205' || '206' || '207' || '504' => '分享者未开启免登录下载，请登录后转存',
      '157' => '网盘空间不足',
      _ => '',
    };
    throw GuangYaException(
      mapped.isNotEmpty
          ? mapped
          : (message.isNotEmpty ? message : '$fallback（code $code）'),
    );
  }

  List<ShareFile> _parseFileArray(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>) _parseFile(item),
    ];
  }

  ShareFile _parseFile(Map<String, dynamic> item) {
    String pick(List<String> keys) {
      for (final key in keys) {
        final value = '${item[key] ?? ''}'.trim();
        if (value.isNotEmpty && value != 'null') return value;
      }
      return '';
    }

    final fid = pick(['fileId', 'file_id', 'id', 'resId', 'resourceId']);
    final name = pick(['fileName', 'name', 'filename', 'dirName', 'title']);
    final sizeText = pick(['fileSize', 'size', 'file_size']);
    final size = int.tryParse(sizeText) ?? 0;
    final resType = '${item['resType'] ?? ''}';
    final dirType = '${item['dirType'] ?? ''}';
    final isDir = switch (resType) {
      '2' => true,
      '1' => false,
      _ =>
        item['isDir'] == true ||
            item['isdir'] == true ||
            item['dir'] == true ||
            item['isFolder'] == true ||
            item['folder'] == true ||
            '${item['dirName'] ?? ''}'.isNotEmpty ||
            const {
              'folder',
              'dir',
              'directory',
              '0',
            }.contains('${item['type'] ?? ''}'.toLowerCase()) ||
            const {
              'folder',
              'dir',
              'directory',
              '0',
            }.contains('${item['fileType'] ?? ''}'.toLowerCase()) ||
            (!name.contains('.') && dirType == '1'),
    };
    final parent = pick(['parentId', 'parentFileId', 'parent_id']);
    final updated = pick([
      'updatedAt',
      'updateTime',
      'modifyTime',
      'modifiedTime',
      'createdAt',
    ]);
    final thumbnail = pick([
      'thumbnail',
      'thumbnailUrl',
      'thumb',
      'cover',
      'coverUrl',
    ]);
    return ShareFile(
      fid: fid,
      name: name,
      size: size,
      isDir: isDir,
      fidToken: '',
      updatedAt: updated,
      parentFid: parent,
      thumbnail: thumbnail.startsWith('https://')
          ? FileThumbnail(url: thumbnail)
          : null,
    );
  }

  List<String> _fileIds(List<ShareFile> files) => [
    for (final file in files) file.fid,
  ];

  /// 分享摘要标题。
  Future<String?> getShareSummary(String shareId) async {
    try {
      final json = await _postBusiness(
        'https://api.guangyapan.com/userres/v1/get_share_summary',
        {'shareId': shareId},
      );
      _checkBusiness(json, '获取分享信息失败');
      final data = _businessData(json) ?? json;
      final title = _firstNonBlank([
        '${data['title'] ?? ''}',
        '${data['shareName'] ?? ''}',
      ]);
      return title.isEmpty ? null : title;
    } catch (_) {
      return null;
    }
  }

  /// 提取码换分享访问令牌。
  Future<String> getShareAccessToken(String shareId, String code) async {
    final json = await _postBusiness(
      'https://api.guangyapan.com/userres/v1/get_share_access_token',
      {'shareId': shareId, 'code': code},
    );
    _checkBusiness(json, '获取分享令牌失败');
    final data = _businessData(json);
    final token = data == null
        ? ''
        : _firstNonBlank([
            '${data['accessToken'] ?? ''}',
            '${data['access_token'] ?? ''}',
          ]);
    if (token.isEmpty) throw const GuangYaException('分享链接无效');
    return token;
  }

  /// 分享列目录，返回 (列表, 下一页游标)。
  Future<(List<ShareFile>, String?)> listShareFiles({
    required String accessToken,
    required String parentId,
    String? cursor,
  }) async {
    final body = <String, dynamic>{
      'parentId': parentId,
      'pageSize': 100,
      'orderBy': 0,
      'sortType': 0,
      'accessToken': accessToken,
      if (cursor != null && cursor.isNotEmpty)
        'cursor': int.tryParse(cursor) ?? cursor,
    };
    final json = await _postBusiness(
      'https://api.guangyapan.com/userres/v1/get_share_page_files_list',
      body,
    );
    _checkBusiness(json, '获取分享文件列表失败');
    final data = _businessData(json);
    if (data == null) return (const <ShareFile>[], null);
    final raw =
        data['list'] ??
        data['items'] ??
        data['files'] ??
        data['records'] ??
        data['content'];
    final files = _parseFileArray(raw);
    final next = '${data['cursor'] ?? ''}';
    final hasMore = data.containsKey('hasMore')
        ? data['hasMore'] == true
        : data.containsKey('total')
        ? ((int.tryParse('${data['total']}') ?? 0) >
              (int.tryParse(next) ?? files.length))
        : (files.length >= 100 && next.isNotEmpty);
    return (files, hasMore && next.isNotEmpty ? next : null);
  }

  /// 分享取直链；业务码 207 抛 [GuangYaShareRestrictedException]。
  Future<DownloadLink> getShareDownloadUrl({
    required ShareFile file,
    required String accessToken,
  }) async {
    final json = await _postBusiness(
      'https://api.guangyapan.com/userres/v1/get_share_download_url',
      {'fileId': file.fid, 'accessToken': accessToken},
    );
    if ('${json['code'] ?? ''}' == '207') {
      throw const GuangYaShareRestrictedException();
    }
    _checkBusiness(json, '获取下载直链失败');
    final data = _businessData(json);
    if (data == null) throw const GuangYaException('获取下载直链失败');
    final url = _firstNonBlank([
      '${data['signedURL'] ?? ''}',
      '${data['signedUrl'] ?? ''}',
      '${data['downloadUrl'] ?? ''}',
      '${data['download_url'] ?? ''}',
      '${data['url'] ?? ''}',
      '${data['cdnUrl'] ?? ''}',
    ]);
    if (url.isEmpty) throw const GuangYaException('未获取到有效下载地址');
    final size = int.tryParse('${data['size'] ?? ''}') ?? file.size;
    return DownloadLink(
      fid: file.fid,
      fileName: file.name,
      url: url,
      size: size,
      cookie: '',
    );
  }

  /// 转存分享到个人盘。
  Future<void> restoreShare({
    required String accountToken,
    required String shareToken,
    required List<ShareFile> files,
    required String parentId,
  }) async {
    final json = await _postBusiness(
      'https://api.guangyapan.com/userres/v1/restore_share',
      {
        'accessToken': shareToken,
        'fileIds': _fileIds(files),
        'parentId': parentId,
      },
      accessToken: accountToken,
    );
    _checkBusiness(json, '转存失败');
    final taskId = '${_businessData(json)?['taskId'] ?? ''}';
    if (taskId.isNotEmpty) {
      await waitTask(accountToken, taskId);
    }
  }

  Future<ShareInfo> createShare({
    required String accessToken,
    required List<ShareFile> files,
    required String title,
    required String passcode,
    required int expireDays,
  }) async {
    final json = await _postBusiness(
      'https://api.guangyapan.com/userres/v1/share_file',
      {
        'fileIds': _fileIds(files),
        'title': title,
        'validateDuration': expireDays,
        'shareType': passcode.isNotEmpty ? 1 : 0,
        'code': passcode,
        'autoFillCode': false,
        'trafficLimit': '0',
        'maxRestoreCount': 0,
        'downloadType': 1,
      },
      accessToken: accessToken,
    );
    _checkBusiness(json, '创建分享失败');
    final data = _businessData(json);
    if (data == null) throw const GuangYaException('创建分享失败');
    final shareUrl = '${data['shareUrl'] ?? ''}';
    final shareId = _firstNonBlank([
      '${data['shareId'] ?? ''}',
      '${data['id'] ?? ''}',
    ]);
    final url = shareUrl.isNotEmpty
        ? shareUrl
        : (shareId.isNotEmpty ? '$webSite/s/$shareId' : '');
    if (url.isEmpty) throw const GuangYaException('创建分享失败');
    return ShareInfo(
      shareUrl: url,
      passcode: '${data['code'] ?? passcode}',
      pwdId: shareId,
      title: title,
      expiredType: 1,
    );
  }

  Future<List<ShareFile>> listCloudFiles({
    required String accessToken,
    required String parentId,
  }) async {
    final all = <ShareFile>[];
    final seen = <String>{};
    var page = 0;
    while (page < 1000) {
      final json = await _postBusiness(
        'https://api.guangyapan.com/userres/v1/file/get_file_list',
        {
          'parentId': parentId,
          'pageSize': 100,
          'orderBy': 0,
          'sortType': 0,
          'page': page,
        },
        accessToken: accessToken,
      );
      _checkBusiness(json, '获取文件列表失败');
      final data = _businessData(json);
      if (data == null) break;
      final raw =
          data['list'] ??
          data['items'] ??
          data['files'] ??
          data['records'] ??
          data['content'];
      final files = _parseFileArray(raw);
      if (files.isEmpty) break;
      var added = 0;
      for (final file in files) {
        if (seen.add(file.fid)) {
          all.add(file);
          added++;
        }
      }
      if (added == 0) throw const GuangYaException('文件列表分页异常');
      final total = int.tryParse('${data['total'] ?? ''}') ?? 0;
      if (total > 0 && all.length >= total) break;
      if (total <= 0 && files.length < 100) break;
      page++;
    }
    return all;
  }

  Future<String> createDir({
    required String accessToken,
    required String parentId,
    required String name,
  }) async {
    final json = await _postBusiness(
      'https://api.guangyapan.com/userres/v1/file/create_dir',
      {'parentId': parentId, 'dirName': name, 'failIfNameExist': true},
      accessToken: accessToken,
    );
    _checkBusiness(json, '创建文件夹失败');
    final data = _businessData(json);
    final id = _firstNonBlank([
      '${data?['fileId'] ?? ''}',
      '${data?['id'] ?? ''}',
    ]);
    if (id.isEmpty) throw const GuangYaException('创建文件夹失败');
    return id;
  }

  Future<void> renameFile({
    required String accessToken,
    required ShareFile file,
    required String newName,
  }) async {
    final json = await _postBusiness(
      'https://api.guangyapan.com/userres/v1/file/rename',
      {'fileId': file.fid, 'newName': newName},
      accessToken: accessToken,
    );
    _checkBusiness(json, '重命名失败');
  }

  Future<void> moveFiles({
    required String accessToken,
    required List<ShareFile> files,
    required String toParentId,
  }) async {
    final json = await _postBusiness(
      'https://api.guangyapan.com/userres/v1/file/move_file',
      {'fileIds': _fileIds(files), 'parentId': toParentId},
      accessToken: accessToken,
    );
    _checkBusiness(json, '移动失败');
  }

  Future<void> deleteFiles({
    required String accessToken,
    required List<ShareFile> files,
  }) async {
    final json = await _postBusiness(
      'https://api.guangyapan.com/userres/v1/file/delete_file',
      {'fileIds': _fileIds(files)},
      accessToken: accessToken,
    );
    _checkBusiness(json, '删除失败');
  }

  Future<DownloadLink> getDownloadLink({
    required String accessToken,
    required ShareFile file,
  }) async {
    final json = await _postBusiness(
      'https://api.guangyapan.com/userres/v1/get_res_download_url',
      {'fileId': file.fid},
      accessToken: accessToken,
    );
    _checkBusiness(json, '获取下载直链失败');
    final data = _businessData(json);
    final url = data == null
        ? ''
        : _firstNonBlank([
            '${data['signedURL'] ?? ''}',
            '${data['signedUrl'] ?? ''}',
            '${data['downloadUrl'] ?? ''}',
            '${data['download_url'] ?? ''}',
            '${data['url'] ?? ''}',
            '${data['cdnUrl'] ?? ''}',
          ]);
    if (url.isEmpty) throw const GuangYaException('未获取到有效下载地址');
    return DownloadLink(
      fid: file.fid,
      fileName: file.name,
      url: url,
      size: file.size,
      cookie: '',
    );
  }

  Future<void> waitTask(String accessToken, String taskId) async {
    for (var i = 0; i < 80; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 750));
      final json = await _postBusiness(
        'https://api.guangyapan.com/userres/v1/get_task_status',
        {'taskId': taskId},
        accessToken: accessToken,
      );
      if (!_isSuccess(json)) continue;
      final data = _businessData(json);
      final status = '${data?['status'] ?? data?['taskStatus'] ?? ''}';
      if (status == '2' || status == '3' || status == 'success') return;
    }
    throw const GuangYaException('任务超时，请稍后重试');
  }

  Future<QuotaInfo> getQuota({required String accessToken}) async {
    final json = await _postBusiness(
      'https://api.guangyapan.com/assets/v1/get_assets',
      const <String, dynamic>{},
      accessToken: accessToken,
    );
    _checkBusiness(json, '获取空间信息失败');
    final data = _businessData(json);
    if (data == null) throw const GuangYaException('获取空间信息失败');
    final total = int.tryParse('${data['totalSpaceSize'] ?? ''}') ?? 0;
    final used = int.tryParse('${data['usedSpaceSize'] ?? ''}') ?? 0;
    return QuotaInfo(used: used, total: total);
  }

  /// 上传文件（对齐 Android `GuangYaApi.upload`）。
  ///
  /// 先向业务接口登记 MD5 换 OSS 临时凭据（业务码 156 为秒传命中），
  /// 再走 OSS V1 直传 / 分段上传，最后轮询任务状态拿 fileId。
  /// 返回的 fileId 不带 `f:` 前缀。
  Future<String> upload({
    required UploadIo io,
    required UploadSource file,
    required String parentId,
    required String accessToken,
  }) async {
    io.progress(UploadPhase.preparing, 0);
    final md5 = await io.digest('MD5');
    final json = await _postUploadJson(
      _uploadTokenUrl,
      {
        'capacity': 2,
        'name': file.name,
        'parentId': parentId,
        'res': {'fileSize': file.size, 'md5': md5},
      },
      accessToken: accessToken,
      cancelToken: io.cancelToken,
    );
    final code = '${json['code'] ?? ''}';
    if (code != '156') {
      _checkUpload(json, '创建上传任务失败');
    }
    final data = _businessData(json) ?? json;
    final taskId = '${data['taskId'] ?? ''}'.trim();
    if (taskId.isEmpty) {
      throw const UploadException('光鸭未创建上传任务');
    }
    if (code != '156') {
      String field(String key) {
        final direct = '${data[key] ?? ''}'.trim();
        if (direct.isNotEmpty) return direct;
        final creds = data['creds'];
        if (creds is Map) return '${creds[key] ?? ''}'.trim();
        return '';
      }

      await _ossUpload(
        io: io,
        file: file,
        endpoint: _firstNonBlank([
          '${data['fullEndPoint'] ?? ''}',
          '${data['endPoint'] ?? ''}',
        ]),
        bucket: '${data['bucketName'] ?? ''}',
        objectKey: '${data['objectPath'] ?? ''}',
        accessKey: _firstNonBlank([field('accessKeyID'), field('accessKeyId')]),
        secretKey: field('secretAccessKey'),
        securityToken: field('sessionToken'),
      );
    }
    io.progress(UploadPhase.finishing, file.size);
    for (var poll = 0; poll < _uploadMaxPolls; poll++) {
      io.cancelToken.throwIfCancelled();
      final status = await _postUploadJson(
        _uploadTaskInfoUrl,
        {'taskId': taskId},
        accessToken: accessToken,
        cancelToken: io.cancelToken,
      );
      final fileId = '${_businessData(status)?['fileId'] ?? ''}'.trim();
      if (fileId.isNotEmpty) return fileId;
      final statusCode = '${status['code'] ?? ''}';
      if (statusCode.isNotEmpty &&
          statusCode != '0' &&
          !_uploadPendingCodes.contains(statusCode)) {
        _checkUpload(status, '查询上传结果失败');
      }
      await Future<void>.delayed(
        const Duration(milliseconds: _uploadPollIntervalMs),
      );
    }
    throw const UploadException('光鸭正在校验上传内容，请稍后刷新列表');
  }

  Future<Map<String, dynamic>> _postUploadJson(
    String url,
    Map<String, dynamic> body, {
    required String accessToken,
    required UploadCancelToken cancelToken,
  }) async {
    final payload = utf8.encode(jsonEncode(body));
    final response = await const UploadHttp().send(
      method: 'POST',
      url: url,
      headers: _businessHeaders(accessToken: accessToken),
      body: Stream<List<int>>.value(payload),
      contentLength: payload.length,
      cancelToken: cancelToken,
    );
    final json = _decodeUploadJson(response.text);
    if (json == null) {
      if (response.text.trim().isEmpty) {
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw UploadException('请求失败（HTTP ${response.statusCode}）');
        }
        throw const UploadException('请求失败：响应为空');
      }
      throw UploadException('响应解析失败（HTTP ${response.statusCode}）');
    }
    return json;
  }

  void _checkUpload(Map<String, dynamic> json, String fallback) {
    try {
      _checkBusiness(json, fallback);
    } on GuangYaException catch (error) {
      throw UploadException(error.message);
    }
  }

  /// OSS V1 临时凭据直传（对齐 Android `UploadIo.ossMultipart`）。
  Future<void> _ossUpload({
    required UploadIo io,
    required UploadSource file,
    required String endpoint,
    required String bucket,
    required String objectKey,
    required String accessKey,
    required String secretKey,
    required String securityToken,
  }) async {
    if (endpoint.trim().isEmpty ||
        bucket.trim().isEmpty ||
        objectKey.trim().isEmpty ||
        accessKey.trim().isEmpty ||
        secretKey.trim().isEmpty) {
      throw const UploadException('网盘未返回完整上传凭据');
    }
    var base = endpoint.trim();
    if (!base.startsWith('http://') && !base.startsWith('https://')) {
      base = 'https://$base';
    }
    final schemeEnd = base.indexOf('://') + 3;
    final originRest = base
        .substring(schemeEnd)
        .replaceFirst(RegExp(r'/+$'), '');
    final host = originRest.split('/').first;
    final finalHost = host.startsWith('$bucket.') ? host : '$bucket.$host';
    final baseUrl = '${base.substring(0, schemeEnd)}$finalHost';
    final objectPath = objectKey.split('/').map(_escapeUpload).join('/');
    final url = '$baseUrl/$objectPath';

    String signature(
      String method,
      String type,
      String date,
      String canonical,
    ) {
      final tokenPart = securityToken.trim().isEmpty
          ? ''
          : 'x-oss-security-token:$securityToken\n';
      final toSign =
          '$method\n\n$type\n$date\n$tokenPart/$bucket/$objectKey$canonical';
      final digest = Hmac(
        sha1,
        utf8.encode(secretKey),
      ).convert(utf8.encode(toSign));
      return 'OSS $accessKey:${base64Encode(digest.bytes)}';
    }

    bool successful(UploadHttpResponse response) =>
        response.statusCode >= 200 && response.statusCode < 300;

    Future<UploadHttpResponse> request({
      required String method,
      Map<String, String> parameters = const {},
      String? body,
      int? start,
      int? end,
    }) async {
      final date = _httpDateUpload();
      final type = start == null ? 'application/xml' : file.mimeType;
      final keys = parameters.keys.toList()..sort();
      final canonicalQuery = keys
          .map((key) {
            final value = parameters[key] ?? '';
            return value.isEmpty
                ? _escapeUpload(key)
                : '${_escapeUpload(key)}=${_escapeUpload(value)}';
          })
          .join('&');
      final canonical = canonicalQuery.isEmpty ? '' : '?$canonicalQuery';
      final target = canonicalQuery.isEmpty ? url : '$url?$canonicalQuery';
      final headers = <String, String>{
        'Authorization': signature(method, type, date, canonical),
        'Date': date,
        'Content-Type': type,
        if (securityToken.trim().isNotEmpty)
          'x-oss-security-token': securityToken,
      };
      final payload = utf8.encode(body ?? '');
      var attempt = 0;
      while (true) {
        io.cancelToken.throwIfCancelled();
        try {
          return await const UploadHttp().send(
            method: method,
            url: target,
            headers: headers,
            body: start == null
                ? Stream<List<int>>.value(payload)
                : io.open(start: start, end: end ?? file.size),
            contentLength: start == null
                ? payload.length
                : (end ?? file.size) - start,
            cancelToken: io.cancelToken,
            onSent: start == null
                ? null
                : (sent) => io.progress(UploadPhase.uploading, start + sent),
          );
        } on UploadException catch (error) {
          if (error.cancelled || io.cancelToken.isCancelled) rethrow;
          final retryable =
              error.message.startsWith('网络错误：') ||
              error.message.startsWith('上传请求失败：') ||
              error.message == '上传响应超时';
          if (start == null || attempt >= 1 || !retryable) rethrow;
          attempt++;
          await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
        }
      }
    }

    if (file.size == 0) {
      final response = await request(method: 'PUT', start: 0, end: 0);
      if (!successful(response) || _xmlErrorUpload(response.text)) {
        throw UploadException('网盘上传服务返回错误（HTTP ${response.statusCode}）');
      }
      return;
    }

    final init = await request(
      method: 'POST',
      parameters: const {'uploads': ''},
    );
    if (!successful(init) || _xmlErrorUpload(init.text)) {
      throw UploadException('网盘无法创建分段上传（HTTP ${init.statusCode}）');
    }
    final uploadId = _xmlValueUpload(init.text, 'UploadId');
    if (uploadId.trim().isEmpty) {
      throw const UploadException('网盘未创建分段上传任务');
    }

    final partSize = max(_ossPartSize, (file.size + 8999) ~/ 9000);
    final etags = <String>[];
    var offset = 0;
    var completed = false;
    try {
      while (offset < file.size) {
        final stop = min(file.size, offset + partSize);
        final part = await request(
          method: 'PUT',
          parameters: {
            'partNumber': '${etags.length + 1}',
            'uploadId': uploadId,
          },
          start: offset,
          end: stop,
        );
        if (!successful(part)) {
          throw UploadException('文件上传失败（HTTP ${part.statusCode}）');
        }
        final etag = part.headers['etag'] ?? '';
        if (etag.trim().isEmpty) {
          throw const UploadException('网盘未确认上传分段');
        }
        etags.add(etag);
        offset = stop;
      }
      io.progress(UploadPhase.finishing, file.size);
      final merged = await request(
        method: 'POST',
        parameters: {'uploadId': uploadId},
        body: _completeXmlUpload(etags),
      );
      if (!successful(merged) || _xmlErrorUpload(merged.text)) {
        throw const UploadException('网盘未完成分段合并');
      }
      completed = true;
    } finally {
      if (!completed && !io.cancelToken.isCancelled) {
        try {
          await request(method: 'DELETE', parameters: {'uploadId': uploadId});
        } on UploadException {
          // 取消失败不影响原始异常
        }
      }
    }
  }

  static Map<String, dynamic>? _decodeUploadJson(String raw) {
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

  static String _escapeUpload(String value) {
    final buffer = StringBuffer();
    for (final byte in utf8.encode(value)) {
      final code = byte & 0xFF;
      final safe =
          (code >= 0x30 && code <= 0x39) ||
          (code >= 0x41 && code <= 0x5A) ||
          (code >= 0x61 && code <= 0x7A) ||
          code == 0x2E ||
          code == 0x2D ||
          code == 0x5F ||
          code == 0x7E;
      if (safe) {
        buffer.writeCharCode(code);
      } else {
        buffer
          ..write('%')
          ..write(code.toRadixString(16).toUpperCase().padLeft(2, '0'));
      }
    }
    return buffer.toString();
  }

  static String _httpDateUpload() {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final utc = DateTime.now().toUtc();
    final day = utc.day.toString().padLeft(2, '0');
    final hour = utc.hour.toString().padLeft(2, '0');
    final minute = utc.minute.toString().padLeft(2, '0');
    final second = utc.second.toString().padLeft(2, '0');
    return '${weekdays[utc.weekday - 1]}, $day '
        '${months[utc.month - 1]} ${utc.year} '
        '$hour:$minute:$second GMT';
  }

  static bool _xmlErrorUpload(String body) =>
      RegExp(r'<(?:[\w-]+:)?Error(?:\s|>)').hasMatch(body);

  static String _xmlValueUpload(String body, String tag) {
    final match = RegExp('<$tag>([\\s\\S]*?)</$tag>').firstMatch(body);
    final value = match?.group(1) ?? '';
    return value
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&amp;', '&');
  }

  static String _completeXmlUpload(List<String> etags) {
    final buffer = StringBuffer('<CompleteMultipartUpload>');
    for (var index = 0; index < etags.length; index++) {
      buffer
        ..write('<Part><PartNumber>')
        ..write(index + 1)
        ..write('</PartNumber><ETag>')
        ..write(_xmlEscapeUpload(etags[index]))
        ..write('</ETag></Part>');
    }
    buffer.write('</CompleteMultipartUpload>');
    return buffer.toString();
  }

  static String _xmlEscapeUpload(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  String _firstNonBlank(List<String> values) {
    for (final value in values) {
      if (value.trim().isNotEmpty) return value.trim();
    }
    return '';
  }

  void dispose() => _dio.close(force: true);

  Map<String, dynamic> _asJson(Response<dynamic> response) {
    final data = response.data;
    if (data is Map<String, dynamic>) return data;
    if (data is String) {
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map<String, dynamic>) return decoded;
      } on FormatException {
        // 落到下面
      }
    }
    throw GuangYaException('响应解析失败（HTTP ${response.statusCode}）');
  }
}
