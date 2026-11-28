/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:file_picker/file_picker.dart';
import 'package:mime/mime.dart';

import 'upload_models.dart';

class UploadPicker {
  const UploadPicker();

  Future<List<UploadSource>> pickFiles() async {
    final result = await FilePicker.pickFiles();
    final sources = <UploadSource>[];
    for (final file in result) {
      final path = file.path;
      if (path == null || path.isEmpty) continue;
      final size = await file.length();
      if (size == null) continue;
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
