/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';

import 'download_models.dart';

class DownloadStorage {
  const DownloadStorage();

  static const _channel = MethodChannel('yunx/download_storage');

  Future<SavedDownload> save({
    required String path,
    required String fileName,
    required String mimeType,
  }) async {
    final result = await _channel.invokeMapMethod<String, Object?>('saveFile', {
      'path': path,
      'fileName': fileName,
      'mimeType': mimeType,
    });
    if (result == null || (result['uri'] as String? ?? '').isEmpty) {
      throw const DownloadException('保存到下载目录失败');
    }
    return SavedDownload(
      uri: result['uri'] as String,
      fileName: result['fileName'] as String? ?? fileName,
    );
  }

  Future<void> delete({String uri = '', String path = ''}) async {
    try {
      await _channel.invokeMethod<void>('deleteFile', {
        'uri': uri,
        'path': path,
      });
    } catch (_) {}
  }

  Future<void> open({
    String uri = '',
    String path = '',
    String mimeType = '',
  }) async {
    await _channel.invokeMethod<void>('openFile', {
      'uri': uri,
      'path': path,
      'mimeType': mimeType,
    });
  }
}
