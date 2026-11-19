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

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/auth/xunlei_token_service.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/network/xunlei_api.dart';
import 'package:yunx/data/network/xunlei_web_credential.dart';

/// 按请求返回固定响应，并记录请求，用来断言刷新请求的形态。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  FutureOr<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

Dio _dioWith(_FakeAdapter adapter) {
  final dio = Dio(
    BaseOptions(responseType: ResponseType.plain, validateStatus: (_) => true),
  );
  dio.httpClientAdapter = adapter;
  return dio;
}

String _segment(Map<String, Object> value) =>
    base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

/// 造一个无 padding 的 JWT（只需要第二段可解析）。
String _jwt(int exp) =>
    '${_segment({'alg': 'none'})}.${_segment({'exp': exp, 'sub': 'u1'})}.sig';

int _nowSeconds() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

void main() {
  late AppDatabase db;
  late AccountRepository repository;
  late _FakeAdapter adapter;
  late XunleiTokenService service;

  setUp(() {
    db = AppDatabase.memory();
    repository = AccountRepository(db);
    adapter = _FakeAdapter((_) => _json({'error': 'unexpected'}));
    service = XunleiTokenService(
      repository,
      api: XunleiApi(dio: _dioWith(adapter)),
    );
  });

  tearDown(() => db.close());

  Future<Account> seed({
    String id = 'x1',
    String platform = XunleiTokenService.platformId,
    int? exp,
    String refreshToken = 'rt-1',
    String authType = '',
    String deviceId = 'device-1',
  }) async {
    await repository.upsert(
      id: id,
      platform: platform,
      nickname: '迅雷用户',
      kind: CredentialKind.token,
      credential: {
        'accessToken': exp == null ? 'opaque-token' : _jwt(exp),
        if (refreshToken.isNotEmpty) 'refreshToken': refreshToken,
        'deviceId': deviceId,
        if (authType.isNotEmpty) 'authType': authType,
      },
    );
    return (await repository.byId(id))!;
  }

  test('JWT exp 解析：无 padding、非法 token', () {
    expect(XunleiApi.jwtExp(_jwt(1760000000)), 1760000000);
    expect(XunleiApi.jwtExp('opaque-token'), 0);
    expect(XunleiApi.jwtExp('a.b'), 0);
    expect(XunleiApi.jwtExp(''), 0);
  });

  test('剩余 60 秒内（含已过期/取不到 exp）才续期', () async {
    final base = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    final baseSeconds = base.millisecondsSinceEpoch ~/ 1000;
    final expiresExactlyAtSkew = await seed(
      id: 'boundary',
      exp: baseSeconds + XunleiTokenService.refreshSkewSeconds,
    );
    final expiresAfterSkew = await seed(
      id: 'fresh',
      exp: baseSeconds + XunleiTokenService.refreshSkewSeconds + 1,
    );
    final opaque = await seed(id: 'opaque', exp: null);

    expect(service.needsRefresh(expiresExactlyAtSkew, now: base), isTrue);
    expect(service.needsRefresh(expiresAfterSkew, now: base), isFalse);
    expect(service.needsRefresh(opaque, now: base), isTrue);
  });

  test('App 登录：表单刷新，只覆盖 token 并保留登录信息', () async {
    final before = await seed(
      exp: _nowSeconds() - 5,
      refreshToken: 'rt~1+2/3=',
    );
    final newToken = _jwt(_nowSeconds() + 12 * 3600);
    adapter.handler = (_) =>
        _json({'access_token': newToken, 'refresh_token': 'rt-2'});

    final refreshed = await service.ensureFresh(before);

    expect(adapter.requests, hasLength(1));
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.toString(), XunleiApi.refreshUrl);
    expect(request.headers['X-Device-Id'], 'device-1');
    expect(
      '${request.headers['Content-Type']}',
      contains('application/x-www-form-urlencoded'),
    );
    final body = request.data as String;
    expect(body, contains('grant_type=refresh_token'));
    expect(body, contains('client_id=${XunleiApi.appClientId}'));
    expect(body, contains('client_secret=${XunleiApi.appClientSecret}'));
    // 原版 URLEncoder：~ + / = 都要百分号编码
    expect(body, contains('refresh_token=rt%7E1%2B2%2F3%3D'));

    expect(refreshed.credential['accessToken'], newToken);
    expect(refreshed.credential['refreshToken'], 'rt-2');
    expect(refreshed.nickname, before.nickname);
    expect(refreshed.remark, before.remark);
    expect(refreshed.isPrimary, before.isPrimary);
    expect(refreshed.updatedAt, before.updatedAt);

    final stored = await repository.byId(before.id);
    expect(stored!.credential['accessToken'], newToken);
    expect(stored.credential['refreshToken'], 'rt-2');
    expect(stored.updatedAt, before.updatedAt);
  });

  test('网页登录：JSON + 网页 client_id，且不带 client_secret', () async {
    final account = await seed(
      exp: _nowSeconds() - 5,
      refreshToken: 'rt-web',
      authType: XunleiWebCredential.authType,
    );
    adapter.handler = (_) => _json({
      'access_token': _jwt(_nowSeconds() + 12 * 3600),
      'refresh_token': 'rt-web-2',
    });

    await service.ensureFresh(account);

    final request = adapter.requests.single;
    expect('${request.headers['Content-Type']}', contains('application/json'));
    expect(request.headers['X-Client-Id'], XunleiWebCredential.clientId);
    expect(request.headers['X-Device-Id'], 'device-1');
    expect(request.headers['Origin'], 'https://pan.xunlei.com');
    expect(request.headers['Referer'], 'https://pan.xunlei.com/');
    expect(request.headers['User-Agent'], XunleiWebCredential.desktopUserAgent);
    expect(request.headers['Sec-Ch-Ua'], XunleiWebCredential.desktopSecChUa);

    final body = jsonDecode(request.data as String) as Map<String, dynamic>;
    expect(body['grant_type'], 'refresh_token');
    expect(body['client_id'], XunleiWebCredential.clientId);
    expect(body['refresh_token'], 'rt-web');
    expect(body.containsKey('client_secret'), isFalse);
  });

  test('旧版本网页账号缺 deviceId：续期时补一个并落库', () async {
    final account = await seed(
      exp: _nowSeconds() - 5,
      refreshToken: 'rt-web',
      authType: XunleiWebCredential.authType,
      deviceId: '',
    );
    adapter.handler = (_) => _json({
          'access_token': _jwt(_nowSeconds() + 12 * 3600),
          'refresh_token': 'rt-web-2',
        });

    final refreshed = await service.ensureFresh(account);

    final sentDeviceId = adapter.requests.single.headers['X-Device-Id'];
    expect(sentDeviceId, isA<String>());
    expect((sentDeviceId! as String).length, 32);
    expect(refreshed.credential['deviceId'], sentDeviceId);
  });

  test('token 未临期时直接复用，不发续期请求', () async {
    final account = await seed(exp: _nowSeconds() + 3600);
    adapter.handler = (_) => fail('不应发起续期请求');

    final fresh = await service.ensureFresh(account);

    expect(adapter.requests, isEmpty);
    expect(fresh.credential['accessToken'], account.credential['accessToken']);
  });

  test('服务端拒绝：抛「迅雷登录已过期」且不改动凭证', () async {
    final account = await seed(exp: _nowSeconds() - 5);
    adapter.handler = (_) => _json({'error': 'invalid_grant'}, statusCode: 400);

    await expectLater(
      service.ensureFresh(account),
      throwsA(
        isA<XunleiException>().having(
          (e) => e.message,
          'message',
          XunleiTokenService.loginExpiredMessage,
        ),
      ),
    );

    final stored = await repository.byId(account.id);
    expect(
      stored!.credential['accessToken'],
      account.credential['accessToken'],
    );
    expect(stored.credential['refreshToken'], 'rt-1');
  });

  test('没有 refresh_token 时直接报登录过期，不发请求', () async {
    final account = await seed(exp: _nowSeconds() - 5, refreshToken: '');

    await expectLater(
      service.ensureFresh(account),
      throwsA(
        isA<XunleiException>().having(
          (e) => e.message,
          'message',
          XunleiTokenService.loginExpiredMessage,
        ),
      ),
    );
    expect(adapter.requests, isEmpty);
  });

  test('并发续期合并成一次请求', () async {
    final account = await seed(exp: _nowSeconds() - 5);
    var calls = 0;
    adapter.handler = (_) async {
      calls++;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return _json({
        'access_token': _jwt(_nowSeconds() + 12 * 3600),
        'refresh_token': 'rt-2',
      });
    };

    final results = await Future.wait([
      service.ensureFresh(account),
      service.ensureFresh(account),
    ]);

    expect(calls, 1);
    expect(
      results[0].credential['accessToken'],
      results[1].credential['accessToken'],
    );
    expect(results[0].credential['refreshToken'], 'rt-2');
  });

  test('启动检查只续期临期账号，失败不影响其他账号', () async {
    final expired = await seed(id: 'x1', exp: _nowSeconds() - 5);
    await seed(id: 'x2', exp: _nowSeconds() + 3600);
    // 没有 refresh_token：续期必然失败，但不能阻断启动检查
    await seed(id: 'x3', exp: _nowSeconds() - 5, refreshToken: '');
    // 非迅雷平台的过期 token 不应被处理
    await seed(id: 'q1', platform: 'quark', exp: _nowSeconds() - 5);

    var calls = 0;
    adapter.handler = (options) {
      calls++;
      return _json({
        'access_token': _jwt(_nowSeconds() + 12 * 3600),
        'refresh_token': 'rt-2',
      });
    };

    await service.refreshExpiring();

    expect(calls, 1);
    final stored = await repository.byId(expired.id);
    expect(stored!.credential['refreshToken'], 'rt-2');
  });
}
