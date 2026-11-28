import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/ui/download_live_stats.dart';
import 'package:yunx/ui/wavy_progress.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('下载速度行在暂停退出时保留文本，继续等待时不清空', (tester) async {
    const text = '1.2 MB/s · 剩余 00:03 · 8 线程';
    Widget line({String? value, required bool connecting}) => _host(
      DownloadLiveStatsLine(
        text: value,
        connecting: connecting,
        color: Colors.blue,
      ),
    );

    await tester.pumpWidget(line(value: text, connecting: false));
    expect(find.text(text), findsOneWidget);

    await tester.pumpWidget(line(value: null, connecting: false));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text(text), findsOneWidget);

    await tester.pumpWidget(line(value: null, connecting: true));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text(text), findsOneWidget);

    await tester.pumpWidget(line(value: null, connecting: false));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.getSize(find.byType(DownloadLiveStatsLine)).height,
      lessThan(1),
    );
  });

  testWidgets('速度行保持左对齐', (tester) async {
    await tester.pumpWidget(
      _host(
        const DownloadLiveStatsLine(
          text: '1.0 MB/s · 剩余 00:01 · 8 线程',
          connecting: false,
          color: Colors.blue,
        ),
      ),
    );
    final align = tester.widget<Align>(
      find
          .descendant(
            of: find.byType(DownloadLiveStatsLine),
            matching: find.byType(Align),
          )
          .first,
    );
    expect(align.alignment, AlignmentDirectional.topStart);
    expect(align.widthFactor, 1);
  });

  testWidgets('连接中且没有历史速度时显示正在连接引擎', (tester) async {
    await tester.pumpWidget(
      _host(
        const DownloadLiveStatsLine(
          text: null,
          connecting: true,
          color: Colors.blue,
        ),
      ),
    );
    expect(find.text('正在连接引擎…'), findsOneWidget);
  });

  testWidgets('WavyProgress 数值变化有平滑过渡而不是瞬移', (tester) async {
    final key = GlobalKey<WavyProgressState>();
    await tester.pumpWidget(
      _host(
        WavyProgress(
          key: key,
          value: 0,
          color: Colors.blue,
          trackColor: Colors.grey,
          waving: false,
        ),
      ),
    );
    await tester.pumpWidget(
      _host(
        WavyProgress(
          key: key,
          value: 1,
          color: Colors.blue,
          trackColor: Colors.grey,
          waving: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 180));
    expect(key.currentState!.animatedValue, greaterThan(0.05));
    expect(key.currentState!.animatedValue, lessThan(0.95));
    await tester.pump(const Duration(milliseconds: 300));
    expect(key.currentState!.animatedValue, closeTo(1, 0.001));
  });
}
