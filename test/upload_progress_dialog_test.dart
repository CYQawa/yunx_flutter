/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunx/data/upload/upload_models.dart';
import 'package:yunx/ui/cloud/upload_progress_dialog.dart';

void main() {
  testWidgets('准备阶段没有字节进度时显示不确定进度条', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploadProgressDialog(
            progress: const UploadProgress(
              index: 1,
              count: 1,
              name: '大文件.bin',
              sent: 0,
              size: 1024,
              phase: UploadPhase.preparing,
            ),
            onCancel: () {},
          ),
        ),
      ),
    );

    expect(find.text('准备中（读取并校验文件）'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, isNull);
  });

  testWidgets('上传阶段显示确定的字节进度', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploadProgressDialog(
            progress: const UploadProgress(
              index: 1,
              count: 2,
              name: 'a.bin',
              sent: 256,
              size: 1024,
              phase: UploadPhase.uploading,
            ),
            onCancel: () {},
          ),
        ),
      ),
    );

    expect(find.text('正在上传 1/2'), findsOneWidget);
    expect(find.text('上传中'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0.25);
  });

  testWidgets('文件读取阶段的占位弹窗提示正在读取', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: UploadPreparingDialog())),
    );

    expect(find.text('准备上传'), findsOneWidget);
    expect(find.text('正在读取所选文件…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
