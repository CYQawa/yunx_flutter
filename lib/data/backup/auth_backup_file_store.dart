/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../core/platform.dart';
import 'auth_backup_exception.dart';

/// 一份认证备份文件的内容。
class AuthBackupFile {
  const AuthBackupFile({required this.name, required this.content});

  final String name;
  final String content;
}

/// 备份文件的保存与选择。
abstract interface class AuthBackupFileStore {
  Future<String?> save({
    required String suggestedName,
    required String content,
  });

  Future<AuthBackupFile?> pick();
}

/// Android：沿用原生 Downloads 保存器和系统文件选择器。
class AndroidAuthBackupFileStore implements AuthBackupFileStore {
  const AndroidAuthBackupFileStore({
    this.channel = const MethodChannel('yunx/auth_backup'),
  });

  final MethodChannel channel;

  @override
  Future<String?> save({
    required String suggestedName,
    required String content,
  }) async {
    final saved = await channel.invokeMethod<String>('saveToDownloads', {
      'name': suggestedName,
      'content': content,
    });
    return (saved == null || saved.isEmpty) ? suggestedName : saved;
  }

  @override
  Future<AuthBackupFile?> pick() async {
    final result = await channel.invokeMapMethod<String, dynamic>(
      'pickBackupFile',
    );
    if (result == null) return null;
    return AuthBackupFile(
      name: '${result['name'] ?? 'auth_backup.json'}',
      content: '${result['content'] ?? ''}',
    );
  }
}

/// Windows / macOS：使用系统保存/打开对话框。
class DesktopAuthBackupFileStore implements AuthBackupFileStore {
  const DesktopAuthBackupFileStore();

  @override
  Future<String?> save({
    required String suggestedName,
    required String content,
  }) async {
    final target = await FilePicker.saveFile(
      dialogTitle: '导出认证信息',
      fileName: suggestedName,
      mimeType: 'application/octet-stream',
      bytes: Uint8List.fromList(utf8.encode(content)),
    );
    if (target == null) return null;
    if (target.scheme == 'file') {
      return p.basename(target.toFilePath());
    }
    return target.pathSegments.isEmpty
        ? suggestedName
        : target.pathSegments.last;
  }

  @override
  Future<AuthBackupFile?> pick() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: '导入认证信息',
      type: FileType.custom,
      allowedExtensions: const ['yunx', 'json', 'txt'],
    );
    if (result.isEmpty) return null;
    final file = result.single;
    final bytes = await file.readAsBytes();
    if (bytes.length > 20 * 1024 * 1024) {
      throw const AuthBackupException('备份文件过大');
    }
    try {
      return AuthBackupFile(name: file.name, content: utf8.decode(bytes));
    } on FormatException {
      throw const AuthBackupException('备份文件不是有效的 UTF-8 文本');
    }
  }
}

/// 默认文件存储：Android 走原生通道，桌面走 file_picker。
AuthBackupFileStore defaultAuthBackupFileStore({MethodChannel? channel}) {
  if (AppPlatform.isDesktop) return const DesktopAuthBackupFileStore();
  return AndroidAuthBackupFileStore(
    channel: channel ?? const MethodChannel('yunx/auth_backup'),
  );
}
