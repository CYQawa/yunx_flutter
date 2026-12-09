/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/system/deep_links.dart';
import 'package:yunx/data/system/link_open.dart';
import 'package:yunx/features/settings/link_open_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Android 深链接', () {
    const channel = MethodChannel('yunx/deep_links_test');
    final codec = const StandardMethodCodec();

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('初始化后告知原生 ready，并接收 open 文本', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return null;
          });
      final service = DeepLinkService(channel: channel);
      addTearDown(service.dispose);
      final received = <IncomingLink>[];
      final subscription = service.links.listen(received.add);
      addTearDown(subscription.cancel);

      await service.start();
      expect(calls.map((call) => call.method), contains('ready'));

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            channel.name,
            codec.encodeMethodCall(
              const MethodCall('open', {
                'text': ' https://v.kuaishou.com/K22NSXQz ',
                'pwd': '1234',
                'source': 'share',
              }),
            ),
            (_) {},
          );
      await Future<void>.delayed(Duration.zero);

      expect(received, hasLength(1));
      expect(received.single.text, 'https://v.kuaishou.com/K22NSXQz');
      expect(received.single.pwd, '1234');
      expect(received.single.source, 'share');
    });

    test('页面还没监听时先缓存，订阅后补发', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => null);
      final service = DeepLinkService(channel: channel);
      addTearDown(service.dispose);
      await service.start();

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            channel.name,
            codec.encodeMethodCall(
              const MethodCall('open', {
                'text': 'https://pan.quark.cn/s/abcdef',
                'source': 'link',
              }),
            ),
            (_) {},
          );
      await Future<void>.delayed(Duration.zero);

      final received = <IncomingLink>[];
      final subscription = service.links.listen(received.add);
      addTearDown(subscription.cancel);
      await Future<void>.delayed(Duration.zero);
      expect(received, hasLength(1));
      expect(received.single.text, 'https://pan.quark.cn/s/abcdef');
    });
  });

  test('IncomingLinkController 暂存并只消费一次', () {
    final controller = IncomingLinkController();
    addTearDown(controller.dispose);
    var notified = 0;
    controller.addListener(() => notified++);

    controller.open(const IncomingLink(text: 'https://pan.baidu.com/s/1abc'));
    expect(controller.hasPending, isTrue);
    expect(notified, 1);
    expect(controller.take()?.text, 'https://pan.baidu.com/s/1abc');
    expect(controller.take(), isNull);
  });

  test('链接唤起设置读取原生状态并转发开关', () async {
    const channel = MethodChannel('yunx/link_open_test');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'status') {
            return {'quark': false, 'baidu': true};
          }
          return true;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    const service = LinkOpenService(channel: channel);
    final status = await service.status();
    expect(status['quark'], isFalse);
    expect(status['baidu'], isTrue);
    expect(status['video'], isTrue);

    expect(await service.setEnabled('quark', true), isTrue);
    expect(calls.last.method, 'setEnabled');
    expect(calls.last.arguments['id'], 'quark');
    expect(calls.last.arguments['enabled'], isTrue);

    expect(await service.openSystemSettings(), isTrue);
  });

  testWidgets('链接唤起页展示注册项并立即切换开关', (tester) async {
    const channel = MethodChannel('yunx/link_open_page_test');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'status') {
            return {'quark': false, 'video': true};
          }
          return true;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LinkOpenPage(service: LinkOpenService(channel: channel)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('夸克网盘'), findsOneWidget);
    expect(find.text('视频平台链接'), findsOneWidget);
    expect(find.text('已启用 12 / 13 项'), findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(calls.last.method, 'setEnabled');
    expect(calls.last.arguments['id'], 'quark');
    expect(calls.last.arguments['enabled'], isTrue);
  });
}
