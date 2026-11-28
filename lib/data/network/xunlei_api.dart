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

import '../upload/upload_io.dart';
import '../upload/upload_models.dart';
import 'http_client.dart';
import 'quark_models.dart';
import 'xunlei_upload.dart';
import 'xunlei_web_credential.dart';

/// 迅雷登录中间结果（对应 Android 版 `XunleiLoginStep`）。
class XunleiLoginStep {
  const XunleiLoginStep({
    this.needSms = false,
    this.smsCreditKey = '',
    this.smsToken = '',
    this.sessionKey = '',
    this.sessionId = '',
    this.nickname = '',
    this.userId = '',
    this.reviewUrl = '',
    this.message = '',
  });

  final bool needSms;
  final String smsCreditKey;
  final String smsToken;
  final String sessionKey;
  final String sessionId;
  final String nickname;
  final String userId;
  final String reviewUrl;
  final String message;

  XunleiLoginStep copyWith({String? message}) => XunleiLoginStep(
    needSms: needSms,
    smsCreditKey: smsCreditKey,
    smsToken: smsToken,
    sessionKey: sessionKey,
    sessionId: sessionId,
    nickname: nickname,
    userId: userId,
    reviewUrl: reviewUrl,
    message: message ?? this.message,
  );
}

/// 持久化的设备指纹（deviceId / peerID / devicesign）。
class XunleiDevice {
  const XunleiDevice({
    required this.deviceId,
    required this.peerId,
    required this.deviceSign,
  });

  final String deviceId;
  final String peerId;
  final String deviceSign;
}

/// 迅雷登录接口异常。
class XunleiUnauthorizedException implements Exception {
  const XunleiUnauthorizedException();

  @override
  String toString() => '迅雷登录已过期，请重新登录';
}

class XunleiShareResult {
  const XunleiShareResult({
    required this.title,
    required this.files,
    required this.passCodeToken,
    required this.nextPageToken,
  });

  final String title;
  final List<ShareFile> files;
  final String passCodeToken;
  final String nextPageToken;
}

class XunleiException implements Exception {
  const XunleiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 迅雷账号 / 验证码 / Token 接口（严格对齐 Android 版 `XunleiApi`）。
///
/// 时序：`captcha/init` → `v3/login`（密码，可能返回 review_panel 要求短信）
/// → `v3/sendsms` → `v3/smslogin` → `captcha/init` → `v1/auth/signin/token`。
class XunleiApi {
  XunleiApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;

  /// 最近一次成功请求使用的 captcha token（captcha_invalid 自动重签后会更新）。
  String lastCaptchaToken = '';

  static const String authBase = 'https://xluser-ssl.xunlei.com';
  static const String panBase = 'https://api-pan.xunlei.com';

  static const String appClientId = 'Xp6vsxz_7IYVw2BB';
  static const String appClientSecret = 'Xp6vsy4tN9toTVdMSpomVdXpRmES';
  static const String appClientVersion = '8.31.0.9726';
  static const String appPackageName = 'com.xunlei.downloadprovider';

  static const String appUa =
      'ANDROID-com.xunlei.downloadprovider/8.31.0.9726 netWorkType/5G appid/40 '
      'deviceName/Xiaomi_M2004j7ac deviceModel/M2004J7AC OSVersion/12 protocolVersion/301 '
      'platformVersion/10 sdkVersion/512000 Oauth2Client/0.9 '
      '(Linux 4_14_186-perf-gddfs8vbb238b) (JAVA 0)';
  static const String webUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36';

  static const String loginUrl = '$authBase/xluser.core.login/v3/login';
  static const String sendSmsUrl = '$authBase/xluser.core.login/v3/sendsms';
  static const String smsLoginUrl = '$authBase/xluser.core.login/v3/smslogin';
  static const String tokenUrl = '$authBase/v1/auth/signin/token';
  static const String refreshUrl = '$authBase/v1/auth/token';
  static const String captchaInitUrl = '$authBase/v1/shield/captcha/init';
  static const String aboutUrl = '$panBase/drive/v1/about';
  static const String filesUrl = '$panBase/drive/v1/files';
  static const String shareUrl = '$panBase/drive/v1/share';
  static const String shareDetailUrl = '$panBase/drive/v1/share/detail';
  static const String restoreUrl = '$panBase/drive/v1/share/restore';
  static const String tasksUrl = '$panBase/drive/v1/tasks';
  static const String webOrigin = 'https://pan.xunlei.com';

  /// Android 端 captcha 盐（10 个，alist 源码确认）
  static const List<String> captchaSalts = [
    '9uJNVj/wLmdwKrJaVj/omlQ',
    'Oz64Lp0GigmChHMf/6TNfxx7O9PyopcczMsnf',
    'Eb+L7Ce+Ej48u',
    'jKY0',
    'ASr0zCl6v8W4aidjPK5KHd1Lq3t+vBFf41dqv5+fnOd',
    'wQlozdg6r1qxh0eRmt3QgNXOvSZO6q/GXK',
    'gmirk+ciAvIgA/cxUUCema47jr/YToixTT+Q6O',
    '5IiCoM9B1/788ntB',
    'P07JH0h6qoM6TSUAK2aL9T5s2QBVeY9JWvalf',
    '+oK0AN',
  ];

  static final Random _random = Random();

  static String newDeviceId() =>
      List.generate(32, (_) => '0123456789abcdef'[_random.nextInt(16)]).join();

  /// 2. 账号密码登录。首次登录必然返回 review_panel(1007)，走短信验证。
  Future<XunleiLoginStep> loginWithPassword({
    required String username,
    required String password,
    required XunleiDevice device,
    String checkCode = '',
  }) async {
    final body =
        _baseLoginBody(
            device: device,
            clientVersion: '25.0.5.25',
            sdkVersion: '513006',
          )
          ..['userName'] = username
          ..['passWord'] = password
          ..['verifyKey'] = ''
          ..['verifyCode'] = checkCode
          ..['isMd5Pwd'] = '0';

    // 官方抓包 v3/login 头：sdk UA + content-type，无 Cookie，无 x-device-id/x-client-id
    final json = await _postJson(
      loginUrl,
      body,
      headers: {
        'User-Agent': 'android-ok-http-client/xl-acc-sdk/version-5.1.3.513006',
        'Content-Type': 'application/json',
      },
    );
    return _parseLoginResponse(json);
  }

  /// 3a. 发送短信验证码（官方：UA=xl-acc-sdk/version-5.0.12.512000，creditkey=""，无 Cookie）
  Future<XunleiLoginStep> sendSms({
    required String mobile,
    required XunleiDevice device,
  }) async {
    final body =
        _baseLoginBody(
            device: device,
            clientVersion: '8.31.0.9726',
            sdkVersion: '231500',
          )
          ..['mobile'] = mobile
          ..['register'] = '0';

    final json = await _postJson(
      sendSmsUrl,
      body,
      headers: {
        'User-Agent': 'android-ok-http-client/xl-acc-sdk/version-5.0.12.512000',
        'Content-Type': 'application/json',
      },
    );
    return XunleiLoginStep(
      needSms: true,
      smsCreditKey: _str(json['creditkey']),
      smsToken: _str(json['token']),
      message: _firstNonEmpty(_str(json['errorDesc']), '短信已发送'),
    );
  }

  /// 3b. 短信验证码登录
  Future<XunleiLoginStep> smsLogin({
    required String mobile,
    required String smsCode,
    required String creditKey,
    required String smsToken,
    required XunleiDevice device,
  }) async {
    final body =
        _baseLoginBody(
            device: device,
            clientVersion: '8.31.0.9726',
            sdkVersion: '231500',
            creditKey: creditKey,
          )
          ..['mobile'] = mobile
          ..['smsCode'] = smsCode
          ..['token'] = smsToken
          ..['register'] = '0';

    final json = await _postJson(
      smsLoginUrl,
      body,
      headers: {
        'User-Agent': 'android-ok-http-client/xl-acc-sdk/version-5.0.12.512000',
        'Content-Type': 'application/json',
      },
    );
    return _parseLoginResponse(json);
  }

  /// 4. 用 sessionID 换 access_token（POST /v1/auth/signin/token）。
  ///
  /// body：client_id / client_secret / provider=access_end_point_token / signin_token=sessionID；
  /// 请求头必须带 X-Captcha-Token（captcha/init 返回）。
  Future<(String, String)?> exchangeToken({
    required String sessionId,
    required XunleiDevice device,
    required String captchaToken,
  }) async {
    final body = {
      'client_id': appClientId,
      'client_secret': appClientSecret,
      'provider': 'access_end_point_token',
      'signin_token': sessionId,
    };
    try {
      final json = await _postJson(
        tokenUrl,
        body,
        headers: {
          'User-Agent': appUa,
          'Accept': 'application/json;charset=UTF-8',
          'Content-Type': 'application/json',
          'X-Client-Id': appClientId,
          'X-Device-Id': device.deviceId,
          'X-Client-Version': '8.31.0.9726',
          if (captchaToken.isNotEmpty) 'X-Captcha-Token': captchaToken,
        },
      );
      final accessToken = _firstNonEmpty(
        _str(json['access_token']),
        _str(json['accessToken']),
      );
      final refreshToken = _firstNonEmpty(
        _str(json['refresh_token']),
        _str(json['refreshToken']),
      );
      if (accessToken.isEmpty) return null;
      return (accessToken, refreshToken);
    } catch (_) {
      return null;
    }
  }

  /// 用 refresh_token 刷新 access_token（OAuth2 refresh_token）。
  ///
  /// 对齐原版 `XunleiApi.refreshToken`：
  /// - App 登录（密码 / 短信）走表单 + app client_id/client_secret；
  /// - 网页登录（[XunleiWebCredential.authType]）走 JSON + 网页 client_id，
  ///   且**不带** client_secret，同时带桌面 UA 与配套 Sec-CH-UA。
  ///
  /// 失败（含网络异常、响应里没有 access_token）返回 null，由上层提示重新登录。
  Future<(String, String)?> refreshToken({
    required String refreshToken,
    required String deviceId,
    String authType = '',
  }) async {
    final web = authType == XunleiWebCredential.authType;
    try {
      final Response<dynamic> response;
      if (web) {
        final body = {
          'grant_type': 'refresh_token',
          'client_id': XunleiWebCredential.clientId,
          'refresh_token': refreshToken,
        };
        response = await _dio.postUri<dynamic>(
          Uri.parse(refreshUrl),
          data: jsonEncode(body),
          options: Options(
            headers: {
              'Content-Type': 'application/json',
              'X-Device-Id': deviceId,
              'X-Client-Id': XunleiWebCredential.clientId,
              'Origin': 'https://pan.xunlei.com',
              'Referer': 'https://pan.xunlei.com/',
              'User-Agent': XunleiWebCredential.desktopUserAgent,
              'Sec-Ch-Ua': XunleiWebCredential.desktopSecChUa,
              'Sec-Ch-Ua-Mobile': XunleiWebCredential.desktopSecChUaMobile,
              'Sec-Ch-Ua-Platform': XunleiWebCredential.desktopSecChUaPlatform,
            },
            responseType: ResponseType.plain,
          ),
        );
      } else {
        // 原版是 URLEncoder.encode(refreshToken, "UTF-8")：空格为 +、~ 为 %7E，
        // 与 Dart 默认的 encodeQueryComponent 不完全一致，这里按 Java 规则编码。
        final body =
            'grant_type=refresh_token'
            '&client_id=$appClientId'
            '&client_secret=$appClientSecret'
            '&refresh_token=${_javaUrlEncode(refreshToken)}';
        response = await _dio.postUri<dynamic>(
          Uri.parse(refreshUrl),
          data: body,
          options: Options(
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'X-Device-Id': deviceId,
              'User-Agent': appUa,
            },
            responseType: ResponseType.plain,
          ),
        );
      }
      final json = _decode(response.data);
      if (json == null) return null;
      final accessToken = _firstNonEmpty(
        _str(json['access_token']),
        _str(json['accessToken']),
      );
      final newRefreshToken = _firstNonEmpty(
        _str(json['refresh_token']),
        _str(json['refreshToken']),
      );
      if (accessToken.isEmpty) return null;
      return (accessToken, newRefreshToken);
    } catch (_) {
      return null;
    }
  }

  /// 解析 JWT 的 exp（秒）；解析失败返回 0。
  ///
  /// 与原版 `XunleiApi.jwtExp` 一致：取第二段 base64url（无 padding）解出 JSON 的 `exp`。
  static int jwtExp(String token) {
    final payload = _jwtPayload(token);
    if (payload == null) return 0;
    final exp = payload['exp'];
    if (exp is int) return exp;
    if (exp is num) return exp.toInt();
    return int.tryParse('$exp') ?? 0;
  }

  /// 解析 JWT 的 sub（用户 ID）；失败返回空串。
  static String jwtSub(String token) => '${_jwtPayload(token)?['sub'] ?? ''}';

  static Map<String, dynamic>? _jwtPayload(String token) {
    final parts = token.split('.');
    if (parts.length < 2) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final json = jsonDecode(decoded);
      if (json is Map<String, dynamic>) return json;
      if (json is Map) return Map<String, dynamic>.from(json);
    } catch (_) {
      // 非 JWT / 被截断的 token 按「拿不到过期时间」处理
    }
    return null;
  }

  /// captcha/init：换 signin/token 之前必须先拿到验证码盾令牌。
  Future<String?> initCaptcha({
    required XunleiDevice device,
    required String username,
    String action = 'POST:/auth/signin/token',
    String userId = '',
  }) async {
    final ts = DateTime.now().millisecondsSinceEpoch.toString();
    final sign = buildCaptchaSign(device.deviceId, ts);
    final body = {
      'action': action,
      'captcha_token': '',
      'client_id': appClientId,
      'device_id': device.deviceId,
      'meta': {
        'username': username,
        'client_version': appClientVersion,
        'package_name': appPackageName,
        'timestamp': ts,
        'captcha_sign': sign,
        // 真实 user_id，空会得到降级 token
        'user_id': userId,
      },
      'redirect_uri': 'xlaccsdk01://xunlei.com/callback?state=harbor',
    };
    try {
      final json = await _postJson(
        captchaInitUrl,
        body,
        headers: {
          'User-Agent': appUa,
          'Accept': 'application/json;charset=UTF-8',
          'Content-Type': 'application/json',
          'X-Client-Id': appClientId,
          'X-Device-Id': device.deviceId,
          'X-Client-Version': '8.31.0.9726',
        },
      );
      final token = _str(json['captcha_token']);
      return token.isEmpty ? null : token;
    } catch (_) {
      return null;
    }
  }

  // ---------- Pan / 分享 / 个人网盘 ----------

  Future<String?> refreshCaptcha({
    required String deviceId,
    required String action,
    required String oldToken,
    String userId = '',
  }) async {
    final ts = DateTime.now().millisecondsSinceEpoch.toString();
    final sign = buildCaptchaSign(deviceId, ts);
    try {
      final json = await _postJson(
        captchaInitUrl,
        {
          'client_id': appClientId,
          'action': action,
          'device_id': deviceId,
          'redirect_uri': 'xlaccsdk01://xunlei.com/callback?state=harbor',
          'meta': {
            'client_version': appClientVersion,
            'package_name': appPackageName,
            'timestamp': ts,
            'captcha_sign': sign,
            'user_id': userId,
          },
          'captcha_token': oldToken,
        },
        headers: {
          'User-Agent': appUa,
          'Accept': 'application/json;charset=UTF-8',
          'Content-Type': 'application/json',
          'X-Client-Id': appClientId,
          'X-Device-Id': deviceId,
          'X-Client-Version': '8.31.0.9726',
        },
      );
      final token = _str(json['captcha_token']);
      return token.isEmpty ? null : token;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _panCall({
    required String url,
    required String method,
    required String action,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
    Map<String, dynamic>? body,
    bool allowCaptchaRefresh = true,
  }) async {
    var captcha = captchaToken;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await _dio.requestUri<dynamic>(
          Uri.parse(url),
          data: body == null ? null : jsonEncode(body),
          options: Options(
            method: method,
            headers: {
              'User-Agent': webUa,
              'X-Device-Id': deviceId,
              'X-Client-Version': '8.31.0.9726',
              'Content-Type': 'application/json',
              'Origin': webOrigin,
              'Referer': '$webOrigin/',
              if (accessToken.isNotEmpty)
                'Authorization': 'Bearer $accessToken',
              if (captcha.isNotEmpty) 'X-Captcha-Token': captcha,
            },
            validateStatus: (_) => true,
            responseType: ResponseType.plain,
          ),
        );
        final json =
            _decode(response.data) ??
            (throw XunleiException('迅雷响应解析失败（HTTP ${response.statusCode}）'));
        final status = response.statusCode ?? 0;
        final error = _str(json['error']);
        if (status == 401 || error == 'unauthenticated') {
          throw const XunleiUnauthorizedException();
        }
        if (json.containsKey('error') && error.isNotEmpty) {
          if (allowCaptchaRefresh &&
              error == 'captcha_invalid' &&
              attempt == 0) {
            final refreshed = await refreshCaptcha(
              deviceId: deviceId,
              action: action,
              oldToken: captcha,
              userId: userId,
            );
            if (refreshed != null) {
              captcha = refreshed;
              lastCaptchaToken = refreshed;
              continue;
            }
          }
          final description = _str(json['error_description']);
          final message = _str(json['message']);
          throw XunleiException(
            description.isNotEmpty
                ? description
                : (message.isNotEmpty ? message : error),
          );
        }
        if (status < 200 || status >= 300) {
          throw XunleiException('迅雷请求失败（$status）');
        }
        lastCaptchaToken = captcha;
        final data = json['data'];
        return data is Map<String, dynamic> ? data : json;
      } on XunleiUnauthorizedException {
        rethrow;
      } on XunleiException {
        rethrow;
      } on DioException catch (error) {
        throw XunleiException(error.message ?? '网络请求失败');
      }
    }
    throw const XunleiException('迅雷验证码刷新失败');
  }

  Future<XunleiShareResult> getShare({
    required String shareId,
    required String passCode,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
    String pageToken = '',
  }) async {
    final uri = Uri.parse(shareUrl).replace(
      queryParameters: {
        'share_id': shareId,
        'pass_code': passCode,
        'limit': '100',
        'page_token': pageToken,
        'thumbnail_size': 'SIZE_SMALL',
      },
    );
    final data = await _panCall(
      url: uri.toString(),
      method: 'GET',
      action: 'GET:/drive/v1/share',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
      allowCaptchaRefresh: accessToken.isNotEmpty,
    );
    switch (_str(data['share_status'])) {
      case 'PASS_CODE_EMPTY':
        throw const XunleiException('请输入提取码');
      case 'PASS_CODE_ERROR':
        throw const XunleiException('提取码错误');
      case 'PASS_CODE_NEED':
        throw const XunleiException('该分享需要提取码');
    }
    return XunleiShareResult(
      title: _str(data['title']),
      files: _parseFiles(data['files']),
      passCodeToken: _str(data['pass_code_token']),
      nextPageToken: _str(data['next_page_token']),
    );
  }

  Future<(List<ShareFile>, String)> getShareDetail({
    required String shareId,
    required String parentId,
    required String passCodeToken,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
    String pageToken = '',
  }) async {
    final uri = Uri.parse(shareDetailUrl).replace(
      queryParameters: {
        'share_id': shareId,
        'parent_id': parentId,
        'pass_code_token': passCodeToken,
        'limit': '100',
        'page_token': pageToken,
        'thumbnail_size': 'SIZE_SMALL',
      },
    );
    final data = await _panCall(
      url: uri.toString(),
      method: 'GET',
      action: 'GET:/drive/v1/share/detail',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
      allowCaptchaRefresh: accessToken.isNotEmpty,
    );
    return (_parseFiles(data['files']), _str(data['next_page_token']));
  }

  Future<List<ShareFile>> getFiles({
    required String parentId,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
  }) async {
    final all = <ShareFile>[];
    var token = '';
    for (var page = 0; page < 100; page++) {
      final uri = Uri.parse(filesUrl).replace(
        queryParameters: {
          'parent_id': parentId,
          'page_token': token,
          'limit': '100',
          'with_audit': 'true',
          'filters': '{"trashed":{"eq":false}}',
          'thumbnail_size': 'SIZE_SMALL',
        },
      );
      final data = await _panCall(
        url: uri.toString(),
        method: 'GET',
        action: 'GET:/drive/v1/files',
        accessToken: accessToken,
        deviceId: deviceId,
        captchaToken: captchaToken,
        userId: userId,
      );
      all.addAll(_parseFiles(data['files']));
      token = _str(data['next_page_token']);
      if (token.isEmpty) break;
    }
    return all;
  }

  Future<String> createFolder({
    required String name,
    required String parentId,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
  }) async {
    final data = await _panCall(
      url: filesUrl,
      method: 'POST',
      action: 'POST:/drive/v1/files',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
      body: {
        'kind': 'drive#folder',
        'name': name,
        'parent_id': parentId,
        'space': '',
      },
    );
    final id = _str(data['id']);
    if (id.isEmpty) throw const XunleiException('创建文件夹失败');
    return id;
  }

  // ---------- 上传 ----------

  /// 上传单个文件（对齐 Android 版 XunleiApi.upload）。
  Future<void> upload({
    required UploadIo io,
    required UploadSource source,
    required String parentId,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
  }) async {
    if (source.size <= 0) {
      throw const UploadException('迅雷云盘不支持上传空文件');
    }
    io.cancelToken.throwIfCancelled();
    io.progress(UploadPhase.preparing, 0);

    final blockDigests = <String>[];
    for (final (start, end) in XunleiUploadPlan.blockRanges(source.size)) {
      io.cancelToken.throwIfCancelled();
      blockDigests.add(await io.digest('SHA-1', start: start, end: end));
      io.progress(UploadPhase.preparing, end);
    }
    final gcid = XunleiUploadPlan.gcidFromHex(blockDigests);

    final body = XunleiUploadPlan.precreateFields(
      parentId: parentId,
      name: source.name,
      size: source.size,
      gcid: gcid,
    );
    final Map<String, dynamic> data;
    try {
      data = await _panCall(
        url: filesUrl,
        method: 'POST',
        action: 'POST:/drive/v1/files',
        accessToken: accessToken,
        deviceId: deviceId,
        captchaToken: captchaToken,
        userId: userId,
        body: body,
      );
    } on XunleiUnauthorizedException {
      rethrow;
    } on XunleiException catch (error) {
      throw UploadException(error.message);
    }

    final resumable = data['resumable'];
    final params = resumable is Map ? resumable['params'] : null;
    if (params is Map && params.isNotEmpty) {
      io.cancelToken.throwIfCancelled();
      await XunleiS3Uploader(io: io, source: source).upload(
        endpoint: _str(params['endpoint']),
        bucket: _str(params['bucket']),
        objectKey: _str(params['key']),
        accessKey: _str(params['access_key_id']),
        secretKey: _str(params['access_key_secret']),
        securityToken: _str(params['security_token']),
      );
    }
    io.progress(UploadPhase.finishing, source.size);
  }

  Future<DownloadLink> getFileDetail({
    required String fileId,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
  }) async {
    final data = await _panCall(
      url:
          '$filesUrl/$fileId?_magic=2021&usage=PLAY'
          '&thumbnail_size=SIZE_LARGE&with=hdr10&with=subtitle_files'
          '&with=task&with=public_share_tag',
      method: 'GET',
      action: 'GET:/drive/v1/files/$fileId',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
    );
    final links = data['links'];
    var url = '';
    if (links is Map && links['application/octet-stream'] is Map) {
      url = _str((links['application/octet-stream'] as Map)['url']);
    }
    if (url.isEmpty) url = _str(data['web_content_link']);
    if (url.isEmpty) throw const XunleiException('未获取到下载直链');
    return DownloadLink(
      fid: _str(data['id']),
      fileName: _str(data['name']),
      url: url,
      size: _int(data['size']),
      cookie: '',
    );
  }

  Future<String> restoreShare({
    required String shareId,
    required String passCodeToken,
    required String parentFolderId,
    required String fileId,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
  }) async {
    final data = await _panCall(
      url: restoreUrl,
      method: 'POST',
      action: 'POST:/drive/v1/share/restore',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
      body: {
        'share_id': shareId,
        'pass_code_token': passCodeToken,
        'parent_id': parentFolderId,
        'ancestor_ids': <String>[],
        'file_ids': [fileId],
        'specify_parent_id': true,
      },
    );
    final params = data['params'];
    if (params is Map) {
      final trace = _str(params['trace_file_ids']);
      if (trace.isNotEmpty) {
        try {
          final map = jsonDecode(trace);
          if (map is Map && map[fileId] != null) return '${map[fileId]}';
        } catch (_) {
          // 落到 file_id
        }
      }
    }
    final newId = _str(data['file_id']);
    if (newId.isEmpty) throw const XunleiException('转存失败');
    return newId;
  }

  Future<void> deleteFiles({
    required List<String> ids,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
  }) async {
    await _panCall(
      url: '$filesUrl:batchTrash',
      method: 'POST',
      action: 'POST:/drive/v1/files:batchTrash',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
      body: {'ids': ids, 'space': ''},
    );
  }

  Future<void> moveFiles({
    required List<String> ids,
    required String toParentId,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
  }) async {
    await _panCall(
      url: '$filesUrl:batchMove',
      method: 'POST',
      action: 'POST:/drive/v1/files:batchMove',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
      body: {
        'ids': ids,
        'to': {'parent_id': toParentId, 'space': ''},
        'space': '',
      },
    );
  }

  Future<void> renameFile({
    required String fileId,
    required String name,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
  }) async {
    await _panCall(
      url: '$filesUrl/$fileId',
      method: 'PATCH',
      action: 'PATCH:/drive/v1/files/$fileId',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
      body: {'name': name},
    );
  }

  Future<ShareInfo> createShare({
    required List<String> fileIds,
    required String title,
    required String expirationDays,
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
    String passCode = '',
  }) async {
    final data = await _panCall(
      url: shareUrl,
      method: 'POST',
      action: 'POST:/drive/v1/share',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
      body: {
        'file_ids': fileIds,
        'share_to': 'copy',
        'params': {
          'subscribe_push': 'false',
          'WithPassCodeInLink': 'true',
          'with_pass_code_in_link': 'true',
          if (passCode.isNotEmpty) 'pass_code': passCode,
        },
        'title': title.isEmpty ? '分享文件' : title,
        'restore_limit': '-1',
        'expiration_days': expirationDays,
      },
    );
    final url = _str(data['share_url']);
    if (url.isEmpty) throw const XunleiException('创建分享失败');
    return ShareInfo(
      shareUrl: url,
      passcode: _str(data['pass_code']),
      pwdId: _str(data['share_id']),
      title: _str(data['title']).isEmpty ? title : _str(data['title']),
      expiredType: 0,
    );
  }

  Future<QuotaInfo> getQuota({
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
  }) async {
    final data = await _panCall(
      url: aboutUrl,
      method: 'GET',
      action: 'GET:/drive/v1/about',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
    );
    final quota = data['quota'];
    if (quota is! Map) return const QuotaInfo(used: 0, total: 0);
    return QuotaInfo(
      used: _int(quota['usage']),
      total: _int(quota['limit']),
      usedInTrash: _int(quota['usage_in_trash']),
    );
  }

  Future<String> ensureTempDir({
    required String accessToken,
    required String deviceId,
    required String captchaToken,
    String userId = '',
  }) async {
    final root = await getFiles(
      parentId: '',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
    );
    for (final file in root) {
      if (file.isDir && file.name == 'YunX临时转存') return file.fid;
    }
    return createFolder(
      name: 'YunX临时转存',
      parentId: '',
      accessToken: accessToken,
      deviceId: deviceId,
      captchaToken: captchaToken,
      userId: userId,
    );
  }

  List<ShareFile> _parseFiles(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>)
          ShareFile(
            fid: _str(item['id']),
            name: _str(item['name']),
            size: _int(item['size']),
            isDir: _str(item['kind']) == 'drive#folder',
            fidToken: '',
            updatedAt: _str(item['modified_time']),
            parentFid: _str(item['parent_id']),
            thumbnail: _str(item['thumbnail_link']).startsWith('https://')
                ? FileThumbnail(
                    url: _str(item['thumbnail_link']),
                    headers: {'User-Agent': appUa},
                  )
                : null,
          ),
    ];
  }

  /// 校验 access_token 是否真的能用（网页登录落库前调用）。
  ///
  /// 必须校验传入的这个 token：实例缓存属于上一次（可能是另一个账号）的登录。
  Future<bool> verifyAccessToken({
    required String accessToken,
    required XunleiDevice device,
    required String captchaToken,
  }) async {
    if (accessToken.isEmpty) return false;
    try {
      final response = await _dio.getUri<dynamic>(
        Uri.parse(aboutUrl),
        options: Options(
          headers: {
            'User-Agent': webUa,
            'X-Device-Id': device.deviceId,
            'X-Client-Version': '8.31.0.9726',
            'Content-Type': 'application/json',
            'Origin': 'https://pan.xunlei.com',
            'Referer': 'https://pan.xunlei.com/',
            'Authorization': 'Bearer $accessToken',
            if (captchaToken.isNotEmpty) 'X-Captcha-Token': captchaToken,
          },
          responseType: ResponseType.plain,
        ),
      );
      if ((response.statusCode ?? 0) < 200 ||
          (response.statusCode ?? 0) >= 300) {
        return false;
      }
      final json = _decode(response.data);
      if (json == null) return false;
      // App 通道包在 data 里，网页（webToken）通道是顶层 kind/quota
      return json['data'] is Map || _str(json['kind']) == 'drive#about';
    } catch (_) {
      return false;
    }
  }

  /// captcha_sign：client_id+client_version+package_name+device_id+timestamp_ms
  /// → 10 层 md5(raw+salt)，前缀 "1."
  static String buildCaptchaSign(String deviceId, String tsMs) {
    var hash = '$appClientId$appClientVersion$appPackageName$deviceId$tsMs';
    for (final salt in captchaSalts) {
      hash = md5.convert(utf8.encode('$hash$salt')).toString();
    }
    return '1.$hash';
  }

  /// 解析 reviewurl（review_panel 返回的验证面板链接）的查询参数。
  static Map<String, String> parseReviewUrl(String reviewUrl) {
    final map = <String, String>{};
    final query = reviewUrl.contains('?')
        ? reviewUrl.substring(reviewUrl.indexOf('?') + 1)
        : '';
    for (final pair in query.split('&')) {
      if (pair.isEmpty) continue;
      final index = pair.indexOf('=');
      if (index < 0) {
        map[pair] = '';
      } else {
        map[pair.substring(0, index)] = Uri.decodeComponent(
          pair.substring(index + 1),
        );
      }
    }
    return map;
  }

  Map<String, dynamic> _baseLoginBody({
    required XunleiDevice device,
    required String clientVersion,
    required String sdkVersion,
    String creditKey = '',
  }) => {
    'protocolVersion': '301',
    'sequenceNo': '${10000000 + _random.nextInt(89999999)}',
    'platformVersion': '10',
    'isCompressed': '0',
    'appid': '40',
    'clientVersion': clientVersion,
    'peerID': device.peerId,
    'appName': 'ANDROID-com.xunlei.downloadprovider',
    'sdkVersion': sdkVersion,
    'devicesign': device.deviceSign,
    'netWorkType': 'WIFI',
    'providerName': 'NONE',
    'deviceModel': 'M2004J7AC',
    'deviceName': 'Xiaomi_M2004j7ac',
    'OSVersion': '12',
    'creditkey': creditKey,
    'hl': 'zh-CN',
  };

  /// 解析 v3/login / v3/smslogin 响应
  XunleiLoginStep _parseLoginResponse(Map<String, dynamic> json) {
    final errorCode = _str(json['errorCode']);
    if (errorCode == '0' || _str(json['error']) == 'success') {
      return XunleiLoginStep(
        sessionKey: _str(json['loginKey']),
        sessionId: _str(json['sessionID']),
        nickname: _str(json['nickName']),
        userId: _str(json['userID']),
        message: '登录成功',
      );
    }
    final error = _str(json['error']);
    final verifyType = _str(json['verifyType']);
    final needSms =
        error == 'review_panel' ||
        errorCode == '1007' ||
        verifyType == 'MEA' ||
        verifyType.isNotEmpty;
    return XunleiLoginStep(
      needSms: needSms,
      reviewUrl: _str(json['reviewurl']),
      message: _firstNonEmpty(
        _str(json['errorDesc']),
        _str(json['error_description']),
      ),
    );
  }

  Future<Map<String, dynamic>> _postJson(
    String url,
    Map<String, dynamic> body, {
    required Map<String, String> headers,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.postUri<dynamic>(
        Uri.parse(url),
        data: jsonEncode(body),
        options: Options(headers: headers, responseType: ResponseType.plain),
      );
    } on DioException catch (error) {
      throw XunleiException(error.message ?? '网络请求失败');
    }
    final json = _decode(response.data);
    if (json == null) {
      throw XunleiException('请求失败：响应为空');
    }
    return json;
  }

  static Map<String, dynamic>? _decode(Object? data) {
    if (data == null) return null;
    if (data is Map<String, dynamic>) return data;
    final text = data is String ? data : jsonEncode(data);
    if (text.isEmpty) return null;
    try {
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String _str(Object? value) => value == null ? '' : '$value'.trim();

  void dispose() => _dio.close(force: true);

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }

  static String _firstNonEmpty(String first, String second) =>
      first.isNotEmpty ? first : second;

  /// Java `URLEncoder.encode(value, "UTF-8")` 的等价实现：
  /// 仅保留 ASCII 字母数字与 `. - * _`，空格编码为 `+`，其余按 UTF-8 百分号编码。
  static String _javaUrlEncode(String value) {
    final buffer = StringBuffer();
    for (final byte in utf8.encode(value)) {
      final isUnreserved =
          (byte >= 0x30 && byte <= 0x39) ||
          (byte >= 0x41 && byte <= 0x5a) ||
          (byte >= 0x61 && byte <= 0x7a) ||
          byte == 0x2e || // .
          byte == 0x2d || // -
          byte == 0x2a || // *
          byte == 0x5f; // _
      if (isUnreserved) {
        buffer.writeCharCode(byte);
      } else if (byte == 0x20) {
        buffer.write('+');
      } else {
        buffer.write(
          '%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}',
        );
      }
    }
    return buffer.toString();
  }
}
