/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/auth/account_repository.dart';
import 'package:yunx/data/auth/bookmark_repository.dart';
import 'package:yunx/data/backup/auth_backup_service.dart';
import 'package:yunx/data/db/app_database.dart';
import 'package:yunx/data/settings/app_settings.dart';
import 'package:yunx/features/resolve/resolve_page.dart';
import 'package:yunx/features/settings/about_page.dart';
import 'package:yunx/features/settings/download_threads_page.dart';
import 'package:yunx/features/settings/settings_page.dart';
import 'package:yunx/features/settings/theme_page.dart';
import 'package:yunx/ui/file_name_text.dart';

Widget _scope(AppSettings settings, Widget child) {
  return AppSettingsScope(
    settings: settings,
    child: MaterialApp(home: child),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('主题、文件名与剪贴板设置写入数据库并重新读取', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();

    expect(settings.darkMode, 0);
    expect(settings.themeColorMode, 0);
    expect(settings.fileNameMultiLine, isFalse);
    expect(settings.clipboardSuggestEnabled, isTrue);

    await settings.setDarkMode(2);
    await settings.setThemeColorMode(1);
    await settings.setFileNameMultiLine(true);
    await settings.setClipboardSuggestEnabled(false);
    await settings.setThemeSeedColor(0xFF123456);
    expect(settings.themeColorMode, 2);

    await settings.setThemeColorMode(1);
    await settings.setThemeSeedColor(0xFF123456);
    expect(settings.themeColorMode, 2);

    final reloaded = AppSettings(db);
    await reloaded.load();
    expect(reloaded.darkMode, 2);
    expect(reloaded.themeColorMode, 2);
    expect(reloaded.themeSeedColor, 0xFF123456);
    expect(reloaded.fileNameMultiLine, isTrue);
    expect(reloaded.clipboardSuggestEnabled, isFalse);
  });

  testWidgets('主题页选择外观模式与多行文件名', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();

    await tester.pumpWidget(_scope(settings, const ThemePage()));
    await tester.pumpAndSettle();

    expect(find.text('默认蓝色'), findsNothing);
    await tester.tap(find.text('主题色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色'));
    await tester.pump();
    expect(settings.darkMode, 2);

    await tester.tap(find.text('多行显示'));
    await tester.pump();
    expect(settings.fileNameMultiLine, isTrue);
  });

  testWidgets('关于页展示版本、平台与开源协议', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setOnboardingShown(true);

    await tester.pumpWidget(_scope(settings, const AboutPage()));
    await tester.pumpAndSettle();

    expect(find.text('关于云析'), findsOneWidget);
    expect(find.textContaining('YunX · v1.3.1 (15)'), findsOneWidget);
    expect(find.text('网盘'), findsOneWidget);
    expect(find.text('视频解析'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('GNU AGPL-3.0'), 300);
    expect(find.textContaining('GNU AGPL-3.0'), findsOneWidget);
  });

  testWidgets('设置下载分组只保留线程与目录，并可进入线程页', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();

    await tester.pumpWidget(
      _scope(settings, const MaterialApp(home: SettingsPage())),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('下载线程'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('下载引擎'), findsNothing);
    expect(find.text('其他下载设置'), findsOneWidget);
    expect(find.text('下载目录'), findsOneWidget);

    await tester.tap(find.text('下载线程'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(DownloadThreadsPage), findsOneWidget);
  });

  testWidgets('设置入口通过容器变换打开主题与关于页面', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();

    await tester.pumpWidget(
      _scope(settings, const MaterialApp(home: SettingsPage())),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('主题与外观'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('主题与外观'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(ThemePage), findsOneWidget);
    expect(find.text('外观模式'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(ThemePage), findsNothing);

    await tester.scrollUntilVisible(
      find.text('关于云析'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('关于云析'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(AboutPage), findsOneWidget);
    expect(find.textContaining('YunX · v1.3.1 (15)'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(AboutPage), findsNothing);
  });

  testWidgets('多行文件名设置会改变列表标题行数', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setFileNameMultiLine(true);

    await tester.pumpWidget(
      _scope(
        settings,
        const Scaffold(
          body: Center(
            child: SizedBox(
              width: 120,
              child: FileNameText('一个很长很长很长很长很长很长的文件名.zip'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final text = tester.widget<Text>(find.text('一个很长很长很长很长很长很长的文件名.zip'));
    expect(text.maxLines, 3);
  });

  testWidgets('剪贴板识别：开关开启显示提示，忽略后消失', (tester) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setOnboardingShown(true);

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return const {'text': 'https://pan.quark.cn/s/abcdef'};
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    final repository = AccountRepository(db);
    final page = ResolvePage(
      repository: repository,
      bookmarks: BookmarkRepository(db),
    );
    await tester.pumpWidget(_scope(settings, Scaffold(body: page)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('检测到 夸克网盘 分享链接'), findsOneWidget);
    await tester.tap(find.text('忽略'));
    await tester.pumpAndSettle();
    expect(find.text('检测到 夸克网盘 分享链接'), findsNothing);
  });

  test('认证备份：导出当前登录账号，明文可恢复', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repository = AccountRepository(db);
    await repository.upsert(
      id: 'quark',
      platform: 'quark',
      nickname: '测试账号',
      kind: CredentialKind.cookie,
      credential: const {'cookie': '__pus=abc; __puus=def'},
    );
    await repository.updateRemark('quark', '主号');

    final service = AuthBackupService(repository);
    final json = jsonDecode(
      await service.buildJson(loggedInOnly: true),
    ) as Map<String, dynamic>;
    expect(json['app'], AuthBackupService.appTag);
    expect(json['version'], 1);
    final accounts = json['accounts'] as List;
    expect(accounts, hasLength(1));
    final quark = accounts.single as Map;
    expect(quark['platform'], 'quark');
    expect(quark['id'], 'quark');
    expect(quark['cookie'], contains('__pus=abc'));
    expect(quark['nickname'], '测试账号');
    expect(quark['remark'], '主号');
    expect(quark['isPrimary'], isTrue);

    final anotherDb = AppDatabase.memory();
    addTearDown(anotherDb.close);
    final anotherRepo = AccountRepository(anotherDb);
    final count = await AuthBackupService(anotherRepo)
        .restore(content: jsonEncode(json));
    expect(count, 1);
    final restored = await anotherRepo.byPlatform('quark');
    expect(restored, hasLength(1));
    expect(restored.single.id, 'quark');
    expect(restored.single.remark, '主号');
    expect(restored.single.isPrimary, isTrue);
    expect(restored.single.credential['cookie'], contains('__puus=def'));
  });

  test('认证备份：同一网盘多个账号可完整导出并恢复', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repository = AccountRepository(db);
    await repository.upsert(
      id: 'quark:1',
      platform: 'quark',
      nickname: '甲',
      kind: CredentialKind.cookie,
      credential: const {'cookie': '__pus=a; __puus=b'},
    );
    await repository.upsert(
      id: 'quark:2',
      platform: 'quark',
      nickname: '乙',
      kind: CredentialKind.cookie,
      credential: const {'cookie': '__pus=c; __puus=d'},
    );
    await repository.updateRemark('quark:1', '主号');
    await repository.updateRemark('quark:2', '小号');
    await repository.setPrimary('quark', 'quark:2');

    final service = AuthBackupService(repository);
    final json = jsonDecode(
      await service.buildJson(loggedInOnly: true),
    ) as Map<String, dynamic>;
    final accounts = json['accounts'] as List;
    expect(accounts, hasLength(2));
    final byId = <String, Map>{
      for (final account in accounts.cast<Map>()) '${account['id']}': account,
    };
    expect(byId.keys, containsAll(<String>['quark:1', 'quark:2']));
    expect(byId['quark:1']!['remark'], '主号');
    expect(byId['quark:2']!['remark'], '小号');
    expect(byId['quark:1']!['isPrimary'], isFalse);
    expect(byId['quark:2']!['isPrimary'], isTrue);

    final anotherDb = AppDatabase.memory();
    addTearDown(anotherDb.close);
    final anotherRepo = AccountRepository(anotherDb);
    final backup = jsonEncode(json);
    expect(await AuthBackupService(anotherRepo).restore(content: backup), 2);
    var restored = await anotherRepo.byPlatform('quark');
    expect(restored, hasLength(2));
    final restoredById = {for (final account in restored) account.id: account};
    expect(restoredById.keys, containsAll(<String>['quark:1', 'quark:2']));
    expect(restoredById['quark:1']!.credential['cookie'], contains('__pus=a'));
    expect(restoredById['quark:2']!.credential['cookie'], contains('__pus=c'));
    expect(restoredById['quark:1']!.remark, '主号');
    expect(restoredById['quark:2']!.remark, '小号');
    expect(restoredById['quark:1']!.isPrimary, isFalse);
    expect(restoredById['quark:2']!.isPrimary, isTrue);

    // 同一份备份再导入一次应按 id 更新，不能重复新增。
    expect(await AuthBackupService(anotherRepo).restore(content: backup), 2);
    restored = await anotherRepo.byPlatform('quark');
    expect(restored, hasLength(2));
  });

  test('认证备份：旧格式同平台多账号缺少 id 时不会互相覆盖', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repository = AccountRepository(db);
    final backup = jsonEncode({
      'app': AuthBackupService.appTag,
      'version': 1,
      'accounts': [
        {
          'platform': 'quark',
          'cookie': '__pus=legacy-a; __puus=a',
          'nickname': '旧甲',
          'updatedAt': 1700000000000,
        },
        {
          'platform': 'quark',
          'cookie': '__pus=legacy-b; __puus=b',
          'nickname': '旧乙',
          'updatedAt': 1700000001000,
        },
      ],
    });

    final count = await AuthBackupService(repository).restore(content: backup);
    expect(count, 2);
    final restored = await repository.byPlatform('quark');
    expect(restored, hasLength(2));
    expect(
      restored.map((account) => account.id),
      containsAll(<String>['quark', 'quark:1']),
    );
    expect(
      restored.map((account) => account.credential['cookie']),
      containsAll(<String>[
        '__pus=legacy-a; __puus=a',
        '__pus=legacy-b; __puus=b',
      ]),
    );
  });

  test('认证备份：加密文件识别基于 base64 解码后的 magic', () {
    final raw = <int>[
      ...ascii.encode('YUNX_AUTH_V2'),
      ...List<int>.filled(16 + 12 + 32, 0),
    ];
    final content = base64Encode(raw);
    expect(AuthBackupService.isEncrypted(content), isTrue);
    expect(
      AuthBackupService.isEncrypted('{"app":"yunx_auth_backup"}'),
      isFalse,
    );
    expect(AuthBackupService.isEncrypted('not base64 !!!'), isFalse);
  });

  testWidgets('加密备份解密成功后恢复账号', (tester) async {
    final channel = const MethodChannel('test/auth_backup_ok');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final backup = jsonEncode({
      'app': AuthBackupService.appTag,
      'version': 1,
      'accounts': [
        {
          'platform': 'quark',
          'cookie': '__pus=restored',
          'nickname': '恢复的账号',
          'updatedAt': 1700000000000,
        },
      ],
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'decrypt') return backup;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repository = AccountRepository(db);
    final service = AuthBackupService(repository, channel: channel);
    final raw = <int>[
      ...ascii.encode('YUNX_AUTH_V2'),
      ...List<int>.filled(16 + 12 + 32, 0),
    ];
    final count = await service.restore(
      content: base64Encode(raw),
      password: '12345678',
    );
    expect(count, 1);
    final restored = await repository.byPlatform('quark');
    expect(restored.single.nickname, '恢复的账号');
    expect(restored.single.updatedAt.millisecondsSinceEpoch, 1700000000000);
  });

  testWidgets('加密备份解密失败给出原版提示', (tester) async {
    final channel = const MethodChannel('test/auth_backup');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'decrypt') {
        throw PlatformException(code: 'decrypt_failed');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final db = AppDatabase.memory();
    addTearDown(db.close);
    final service = AuthBackupService(AccountRepository(db), channel: channel);
    final raw = <int>[
      ...ascii.encode('YUNX_AUTH_V2'),
      ...List<int>.filled(16 + 12 + 32, 0),
    ];
    expect(
      () => service.restore(content: base64Encode(raw), password: '12345678'),
      throwsA(
        isA<AuthBackupException>().having(
          (e) => e.message,
          'message',
          '密码错误，解密失败',
        ),
      ),
    );
  });

  testWidgets('设置页导入认证后提示恢复账号数量', (tester) async {
    final channel = const MethodChannel('yunx/auth_backup');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final backup = jsonEncode({
      'app': AuthBackupService.appTag,
      'version': 1,
      'accounts': [
        {'platform': 'quark', 'cookie': '__pus=a; __puus=a', 'nickname': '甲'},
        {'platform': 'quark', 'cookie': '__pus=b; __puus=b', 'nickname': '乙'},
      ],
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'pickBackupFile') {
        return <String, dynamic>{'name': 'backup.json', 'content': backup};
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final db = AppDatabase.memory();
    addTearDown(db.close);
    final repository = AccountRepository(db);
    final settings = AppSettings(db);
    await settings.load();

    await tester.pumpWidget(
      _scope(settings, Scaffold(body: SettingsPage(repository: repository))),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('导入认证信息'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('导入认证信息'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();

    expect(find.text('已恢复 2 个账号的认证信息'), findsOneWidget);
    expect(await repository.byPlatform('quark'), hasLength(2));
  });

  test('网盘排序与隐藏未登录开关持久化', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();

    await settings.setDriveOrder(['quark', 'pan123', 'video:bilibili']);
    await settings.setHideUnloggedDrives(true);

    final reloaded = AppSettings(db);
    await reloaded.load();
    expect(reloaded.driveOrder, ['quark', 'pan123', 'video:bilibili']);
    expect(reloaded.hideUnloggedDrives, isTrue);
  });
}
