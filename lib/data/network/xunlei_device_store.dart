/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../db/app_database.dart';
import 'xunlei_api.dart';

/// 迅雷设备指纹（对齐 Android 版 `XunleiDeviceFingerprint`）：
///
/// - 每台设备首次启动生成唯一 deviceId / peerID / devicesign，此后永久复用；
/// - devicesign 按 §8 公式：`div101.{deviceId}{md5(sha1(deviceId + package + appid + appKey))}`。
///
/// 原版存 SharedPreferences，这里存数据库 meta 表（同样的「一次生成、终身复用」语义）。
class XunleiDeviceStore {
  XunleiDeviceStore(this._database);

  final AppDatabase? _database;

  static const String packageName = 'com.xunlei.downloadprovider';
  static const String appId = '40';
  static const String appKey = '34a062aaa22f906fca4fefe9fb3a3021';
  static const String _keyId = 'xunlei.device_id';
  static const String _keyPeer = 'xunlei.peer_id';
  static const String _keySign = 'xunlei.device_sign';

  XunleiDevice? _cached;

  /// 未初始化时的 fallback：官方抓包真实设备（保持旧行为，绝不崩）
  static const XunleiDevice fallback = XunleiDevice(
    deviceId: '78a70629a2b17d0b4302317ffa94807a',
    peerId: '92df4c42e0926ff55f1c605ebe4c3754',
    deviceSign:
        'div101.78a70629a2b17d0b4302317ffa94807a31491e163e795b39e798ed33ae58858b',
  );

  Future<XunleiDevice> ensure() async {
    if (_cached != null) return _cached!;
    final database = _database;
    if (database == null) {
      _cached = _generate();
      return _cached!;
    }
    try {
      final savedId = await _read(database, _keyId);
      if (savedId != null && savedId.isNotEmpty) {
        final peer = await _read(database, _keyPeer);
        final sign = await _read(database, _keySign);
        _cached = XunleiDevice(
          deviceId: savedId,
          peerId: (peer == null || peer.isEmpty) ? fallback.peerId : peer,
          deviceSign: (sign == null || sign.isEmpty)
              ? deviceSignFor(savedId)
              : sign,
        );
        return _cached!;
      }
      final generated = _generate();
      await _write(database, _keyId, generated.deviceId);
      await _write(database, _keyPeer, generated.peerId);
      await _write(database, _keySign, generated.deviceSign);
      _cached = generated;
      return generated;
    } catch (_) {
      // 数据库异常（例如只读）时退回官方指纹，保证登录流程还能走
      _cached = fallback;
      return fallback;
    }
  }

  static XunleiDevice _generate() {
    final deviceId = XunleiApi.newDeviceId();
    return XunleiDevice(
      deviceId: deviceId,
      peerId: XunleiApi.newDeviceId(),
      deviceSign: deviceSignFor(deviceId),
    );
  }

  /// devicesign：div101.{deviceId}{md5(sha1(deviceId + package_name + appid + app_key))}
  static String deviceSignFor(String deviceId) {
    final base = '$deviceId$packageName$appId$appKey';
    final sha1Hex = sha1.convert(utf8.encode(base)).toString();
    final md5Hex = md5.convert(utf8.encode(sha1Hex)).toString();
    return 'div101.$deviceId$md5Hex';
  }

  Future<String?> _read(AppDatabase database, String key) async {
    final row = await (database.select(database.metaEntries)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> _write(AppDatabase database, String key, String value) async {
    await database.into(database.metaEntries).insertOnConflictUpdate(
          MetaEntriesCompanion.insert(key: key, value: value),
        );
  }
}
