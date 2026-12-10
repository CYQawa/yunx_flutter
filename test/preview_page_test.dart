/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/app/theme/app_theme.dart';
import 'package:yunx/features/player/media_playback_source.dart';
import 'package:yunx/features/preview/preview_page.dart';

void main() {
  testWidgets('视频预览使用内置播放器并透传请求头与 HLS', (tester) async {
    MediaPlaybackSource? captured;
    bool? capturedAutoPlay;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: PreviewPage(
          fileName: '电影.mp4',
          url: 'https://cdn.example.com/movie',
          headers: const {'Referer': 'https://example.com/', 'Cookie': 'a=b'},
          isHls: true,
          playerBuilder: (source, {autoPlay = true}) {
            captured = source;
            capturedAutoPlay = autoPlay;
            return const ColoredBox(
              key: ValueKey('fake-player'),
              color: Colors.black,
            );
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('fake-player')), findsOneWidget);
    expect(captured, isNotNull);
    expect(captured!.kind, MediaPlaybackKind.video);
    expect(captured!.headers['Referer'], 'https://example.com/');
    expect(captured!.headers['Cookie'], 'a=b');
    expect(captured!.isHls, isTrue);
    expect(capturedAutoPlay, isTrue);
  });

  testWidgets('音频预览也走内置播放器', (tester) async {
    MediaPlaybackSource? captured;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness: Brightness.light),
        home: PreviewPage(
          fileName: '歌曲.flac',
          url: 'https://cdn.example.com/song.flac',
          playerBuilder: (source, {autoPlay = true}) {
            captured = source;
            return const SizedBox.expand(key: ValueKey('fake-audio-player'));
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('fake-audio-player')), findsOneWidget);
    expect(captured!.kind, MediaPlaybackKind.audio);
  });
}
