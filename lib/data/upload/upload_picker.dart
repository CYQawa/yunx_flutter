/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:file_picker/file_picker.dart';
import 'package:mime/mime.dart';

import '../log/app_log.dart';
import 'upload_models.dart';

class UploadPicker {
  const UploadPicker();

  Future<List<UploadSource>> pickFiles() async {
    final watch = Stopwatch()..start();
    final List<PlatformFile> result;
    try {
      result = await FilePicker.pickFiles();
    } catch (error, stack) {
      AppLog.instance.error(
        '[上传] 文件选择失败（${watch.elapsedMilliseconds}ms）',
        error: error,
        stack: stack,
      );
      rethrow;
    }
    AppLog.instance.info(
      '[上传] 文件选择完成：${result.length} 个，'
      '耗时 ${watch.elapsedMilliseconds}ms',
    );
    final sources = <UploadSource>[];
    for (final file in result) {
      final path = file.path;
      if (path == null || path.isEmpty) {
        AppLog.instance.warning('[上传] 跳过没有本地路径的文件：${file.name}');
        continue;
      }
      final size = await file.length();
      if (size == null) {
        AppLog.instance.warning('[上传] 读取文件大小失败：${file.name}');
        continue;
      }
      AppLog.instance.info('[上传] 已读取：${file.name}（$size 字节）');
      sources.add(
        UploadSource(
          path: path,
          name: file.name,
          size: size,
          mimeType: lookupMimeType(file.name) ?? 'application/octet-stream',
        ),
      );
    }
    return sources;
  }
}
