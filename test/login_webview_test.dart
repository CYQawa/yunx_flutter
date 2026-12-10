/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/core/platform.dart';
import 'package:yunx/features/login/login_spec.dart';
import 'package:yunx/features/login/login_webview.dart';
import 'package:yunx/features/login/web_login_page.dart';

class _FakeLoginWebView implements LoginWebViewAdapter {
  String cookie = 'sid=ok';
  bool initialized = false;

  @override
  LoginProgressCallback? onProgress;

  @override
  LoginErrorCallback? onError;

  @override
  VoidCallback? onPageFinished;

  @override
  Future<void> initialize() async {
    initialized = true;
  }

  @override
  Future<void> setUserAgent(String userAgent) async {}

  @override
  Future<void> prepareLogin(Uri url) async {
    onProgress?.call(1);
    onPageFinished?.call();
  }

  @override
  Future<void> reload() async {}

  @override
  Future<void> runJavaScript(String script) async {}

  @override
  Future<Object?> runJavaScriptResult(String script) async => null;

  @override
  Future<String> readCookieHeader(String url) async => cookie;

  @override
  Widget build(BuildContext context) => const SizedBox.expand();

  @override
  Future<void> dispose() async {}
}

LoginSpec _spec() => LoginSpec(
  platformId: 'test',
  displayName: '测试平台',
  loginUrl: 'https://example.com/login',
  source: CredentialSource.cookie,
  requiredCookies: const ['sid'],
  validate: (credential) async =>
      credential['cookie'] == 'sid=ok' ? '测试账号' : null,
);

void main() {
  test('Windows 被识别为支持内置网页登录', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(AppPlatform.supportsWebView, isTrue);
  });

  testWidgets('WebLoginPage 初始化适配器后自动采样并返回登录结果', (tester) async {
    final fake = _FakeLoginWebView();
    LoginResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<LoginResult>(
                    MaterialPageRoute(
                      builder: (_) => WebLoginPage(
                        spec: _spec(),
                        webViewFactory: () => fake,
                      ),
                    ),
                  );
                },
                child: const Text('打开登录'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(fake.initialized, isTrue);
    await tester.tap(find.text('知道了'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(result?.nickname, '测试账号');
    expect(result?.credential['cookie'], 'sid=ok');
  });
}
