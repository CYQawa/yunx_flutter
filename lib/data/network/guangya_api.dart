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

import 'http_client.dart';

/// 光鸭登录错误。
class GuangYaException implements Exception {
  const GuangYaException(this.message, {this.captchaRequired = false});

  final String message;
  final bool captchaRequired;

  @override
  String toString() => message;
}

/// 光鸭账号密码登录（对齐 Android 版 GuangYaApi.signIn）。
///
/// 原版会先做人机验证初始化；若服务端要求验证码，会带 `X-Captcha-Token` 重试。
/// 需要用户手动过验证时抛 [GuangYaException.captchaRequired]，由界面提示。
class GuangYaApi {
  GuangYaApi({Dio? dio}) : _dio = dio ?? createApiDio();

  final Dio _dio;

  static const String clientId = 'aMe-8VSlkrbQXpUR';
  static const String accountBase = 'https://account.guangyapan.com';
  static const String webSite = 'https://www.guangyapan.com';
  static const String webUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static const _clientVersion = '0.0.1';
  static const _sdkVersion = '9.1.3';
  static const _protocolVersion = '301';
  static const _deviceModel = 'chrome%2F131.0.0.0';
  static const _deviceName = 'PC-Chrome';
  static const _osVersion = 'Win32';
  static const _platformVersion = '1';

  final Random _random = Random.secure();

  String _hex32() =>
      List.generate(32, (_) => '0123456789abcdef'[_random.nextInt(16)]).join();

  /// 设备签名形如 `wdi10.<deviceId><32位随机>`
  String newDeviceSign(String deviceId) => 'wdi10.$deviceId${_hex32()}';

  /// 账号规范化：11 位手机号补 +86 前缀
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

  Map<String, dynamic> _metaFor(String account) {
    if (account.startsWith('+')) return {'phone_number': account};
    if (account.contains('@')) return {'email': account};
    return {'username': account};
  }

  Options _accountOptions(String deviceId, String deviceSign) {
    final effectiveId = deviceSign.contains('.')
        ? deviceSign.substring(deviceSign.indexOf('.') + 1, deviceSign.length)
        : deviceId;
    final id = effectiveId.length >= 32
        ? effectiveId.substring(0, 32)
        : deviceId;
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

  /// 人机验证初始化，返回 captcha token（可能为空）
  Future<String?> _initCaptcha(
    String deviceId,
    String deviceSign,
    Map<String, dynamic> meta,
    String action,
  ) async {
    final response = await _dio.postUri(
      Uri.parse('$accountBase/v1/shield/captcha/init'),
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
    return token.isEmpty ? null : token;
  }

  /// 账号密码登录，成功返回凭证 map（accessToken / refreshToken / deviceId / deviceSign / account）
  Future<Map<String, String>> signIn({
    required String account,
    required String password,
  }) async {
    final deviceId = _hex32();
    final deviceSign = newDeviceSign(deviceId);
    final normalized = normalizeAccount(account);
    final meta = _metaFor(normalized);

    String? captchaToken;
    try {
      captchaToken = await _initCaptcha(
        deviceId,
        deviceSign,
        meta,
        'POST:/v1/auth/signin',
      );
    } catch (_) {
      // 人机验证初始化失败不阻断，先直接尝试登录
    }

    var attempt = 0;
    while (true) {
      final response = await _dio.postUri(
        Uri.parse('$accountBase/v1/auth/signin'),
        data: {
          'client_id': clientId,
          'username': normalized,
          'password': password,
        },
        options: _accountOptions(deviceId, deviceSign).copyWith(
          headers: {
            ..._accountOptions(deviceId, deviceSign).headers ?? {},
            if (captchaToken != null && captchaToken.isNotEmpty)
              'X-Captcha-Token': captchaToken,
          },
        ),
      );

      final json = _asJson(response);
      final code = '${json['code'] ?? ''}';
      final error = '${json['error'] ?? ''}';

      if (code == 'captcha_required' ||
          error == 'captcha_required' ||
          code == 'captcha_invalid' ||
          error == 'captcha_invalid') {
        if (attempt >= 2) {
          throw const GuangYaException('人机验证未通过，请稍后再试',
              captchaRequired: true);
        }
        attempt++;
        captchaToken = await _initCaptcha(
          deviceId,
          deviceSign,
          meta,
          'POST:/v1/auth/signin',
        );
        continue;
      }

      if (!_isSuccess(json)) {
        throw GuangYaException(_mapError(code.isEmpty ? error : code, json));
      }

      final data = json['data'] is Map ? json['data'] as Map : json;
      final access = '${data['access_token'] ?? data['accessToken'] ?? ''}';
      if (access.isEmpty) {
        throw const GuangYaException('登录失败：未获取到令牌');
      }
      return {
        'accessToken': access,
        'refreshToken':
            '${data['refresh_token'] ?? data['refreshToken'] ?? ''}',
        'deviceId': deviceId,
        'deviceSign': deviceSign,
        'account': normalized,
      };
    }
  }

  bool _isSuccess(Map<String, dynamic> json) {
    if (json['success'] == false) return false;
    if ('${json['error'] ?? ''}'.isNotEmpty) return false;
    final code = '${json['code'] ?? ''}';
    return code.isEmpty || code == '0';
  }

  String _mapError(String code, Map<String, dynamic> json) {
    final message = '${json['msg'] ?? json['message'] ?? json['error_description'] ?? ''}'
        .trim();
    return switch (code) {
      'too_many_requests' => '操作过于频繁，请稍后再试',
      'invalid_password' ||
      'invalid_account_or_password' ||
      'invalid_credentials' ||
      'unauthenticated' ||
      'user_not_found' =>
        '账号或密码不正确',
      'password_required' || 'password_not_set' => '该账号未设置密码，请用验证码登录',
      'verification_required' || 'verification_code_required' => '该账号需要短信验证码登录',
      _ => message.isNotEmpty ? message : '登录失败',
    };
  }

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
