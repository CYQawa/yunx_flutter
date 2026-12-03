/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';

import 'download_models.dart';

enum ApkInstallResult { opened, permissionRequired, notFound, failed }

class DownloadStorage {
  const DownloadStorage();

  static const _channel = MethodChannel('yunx/download_storage');

  Future<SavedDownload> save({
    required String path,
    required String fileName,
    required String mimeType,
    String treeUri = '',
  }) async {
    final result = await _channel.invokeMapMethod<String, Object?>('saveFile', {
      'path': path,
      'fileName': fileName,
      'mimeType': mimeType,
      if (treeUri.isNotEmpty) 'treeUri': treeUri,
    });
    if (result == null || (result['uri'] as String? ?? '').isEmpty) {
      throw const DownloadException('保存到下载目录失败');
    }
    return SavedDownload(
      uri: result['uri'] as String,
      fileName: result['fileName'] as String? ?? fileName,
    );
  }

  Future<SavedDirectory?> pickDirectory() async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'pickDirectory',
    );
    if (result == null) return null;
    final uri = result['uri'] as String? ?? '';
    if (uri.isEmpty) return null;
    return SavedDirectory(
      uri: uri,
      name: result['name'] as String? ?? 'Download',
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

  Future<ApkInstallResult> installApk({
    String uri = '',
    String path = '',
    String fileName = '',
    int? taskId,
  }) async {
    final result = await _channel.invokeMethod<String>('installApk', {
      'uri': uri,
      'path': path,
      'fileName': fileName,
      'taskId': ?taskId,
    });
    return switch (result) {
      'ok' => ApkInstallResult.opened,
      'permission_required' => ApkInstallResult.permissionRequired,
      'not_found' => ApkInstallResult.notFound,
      _ => ApkInstallResult.failed,
    };
  }
}
