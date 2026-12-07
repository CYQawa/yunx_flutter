/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import 'permissions_client.dart';

enum GallerySaveStatus { saved, permissionRequired, failed }

class GallerySaveResult {
  const GallerySaveResult._(this.status, this.fileName, this.message);

  const GallerySaveResult.saved(String fileName)
    : this._(GallerySaveStatus.saved, fileName, null);

  const GallerySaveResult.permissionRequired()
    : this._(GallerySaveStatus.permissionRequired, null, null);

  const GallerySaveResult.failed(String message)
    : this._(GallerySaveStatus.failed, null, message);

  final GallerySaveStatus status;
  final String? fileName;
  final String? message;
}

class GallerySaveException implements Exception {
  const GallerySaveException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 把网络图片保存到 Android 相册。
///
/// 下载在 Dart 侧完成，再通过 `yunx/download_storage` 的 `saveImage` 交给
/// MediaStore；Android 9 及以下缺少 WRITE_EXTERNAL_STORAGE 时会请求一次权限后重试。
class GallerySaver {
  const GallerySaver({this.dio, this.permissions = const PermissionsClient()});

  static const _channel = MethodChannel('yunx/download_storage');
  static const int _maxBytes = 12 * 1024 * 1024;

  final Dio? dio;
  final PermissionsClient permissions;

  Future<GallerySaveResult> saveImageFromUrl({
    required String url,
    required String developerName,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        !uri.hasScheme ||
        (!uri.isScheme('http') && !uri.isScheme('https'))) {
      return const GallerySaveResult.failed('图片地址无效');
    }
    try {
      final client =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              responseType: ResponseType.bytes,
              validateStatus: (_) => true,
              headers: const {'User-Agent': 'YunX'},
            ),
          );
      final response = await client.get<dynamic>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        return GallerySaveResult.failed('图片下载失败（HTTP $status）');
      }
      final raw = response.data;
      if (raw is! List<int> || raw.isEmpty) {
        return const GallerySaveResult.failed('图片内容为空');
      }
      final bytes = Uint8List.fromList(raw);
      if (bytes.length > _maxBytes) {
        return const GallerySaveResult.failed('图片过大，无法保存');
      }
      return await saveImageBytes(
        bytes: bytes,
        developerName: developerName,
        sourceUrl: url,
      );
    } on DioException catch (error) {
      return GallerySaveResult.failed(
        error.message?.trim().isNotEmpty == true
            ? '图片下载失败：${error.message!.trim()}'
            : '图片下载失败',
      );
    } catch (error) {
      return GallerySaveResult.failed('图片下载失败：$error');
    }
  }

  /// Android 原生把 bytes 写入 MediaStore.Images / Pictures/YunX。
  Future<GallerySaveResult> saveImageBytes({
    required Uint8List bytes,
    required String developerName,
    String? sourceUrl,
    String? mimeType,
    String? extension,
  }) async {
    if (bytes.isEmpty) {
      return const GallerySaveResult.failed('图片内容为空');
    }
    if (bytes.length > _maxBytes) {
      return const GallerySaveResult.failed('图片过大，无法保存');
    }
    final type = _imageType(bytes, sourceUrl ?? '', mimeType, extension);
    final fileName = _fileName(developerName, type.extension);
    return _invokeSave(bytes, fileName, type.mimeType, allowRetry: true);
  }

  Future<GallerySaveResult> _invokeSave(
    Uint8List bytes,
    String fileName,
    String mimeType, {
    required bool allowRetry,
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'saveImage',
        {'bytes': bytes, 'fileName': fileName, 'mimeType': mimeType},
      );
      final savedName = result?['fileName'] as String? ?? fileName;
      final uri = result?['uri'] as String? ?? '';
      if (uri.isEmpty) return const GallerySaveResult.failed('保存到相册失败');
      return GallerySaveResult.saved(savedName);
    } on PlatformException catch (error) {
      if (error.code == 'permission_required' && allowRetry) {
        await permissions.requestStorage();
        final snapshot = await permissions.status();
        if (!snapshot.storageGranted) {
          return const GallerySaveResult.permissionRequired();
        }
        return _invokeSave(bytes, fileName, mimeType, allowRetry: false);
      }
      return GallerySaveResult.failed(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : '保存到相册失败',
      );
    } catch (error) {
      return GallerySaveResult.failed('保存到相册失败：$error');
    }
  }

  static ({String mimeType, String extension}) _imageType(
    Uint8List bytes,
    String url,
    String? mimeType,
    String? extension,
  ) {
    final declared = mimeType?.trim().toLowerCase() ?? '';
    if (declared.startsWith('image/') &&
        extension != null &&
        extension.isNotEmpty) {
      return (mimeType: declared, extension: extension.toLowerCase());
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return (mimeType: 'image/jpeg', extension: 'jpg');
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return (mimeType: 'image/png', extension: 'png');
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return (mimeType: 'image/webp', extension: 'webp');
    }
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46) {
      return (mimeType: 'image/gif', extension: 'gif');
    }
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    if (path.endsWith('.png')) return (mimeType: 'image/png', extension: 'png');
    if (path.endsWith('.jpg') || path.endsWith('.jpeg')) {
      return (mimeType: 'image/jpeg', extension: 'jpg');
    }
    if (path.endsWith('.gif')) return (mimeType: 'image/gif', extension: 'gif');
    return (mimeType: 'image/webp', extension: 'webp');
  }

  static String _fileName(String developerName, String extension) {
    var safe = developerName
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
        .trim();
    if (safe.isEmpty) safe = '开发者';
    if (safe.length > 40) safe = safe.substring(0, 40);
    return '${safe}_赞赏码_${DateTime.now().millisecondsSinceEpoch}.$extension';
  }
}
