/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';

/// 引导页需要的系统权限快照。系统版本差异由原生侧统一判断。
class PermissionSnapshot {
  const PermissionSnapshot({
    required this.sdkInt,
    required this.storageRequired,
    required this.storageGranted,
    required this.notificationsEnabled,
    required this.canRequestNotifications,
    required this.batteryIgnored,
  });

  const PermissionSnapshot.fallback()
    : sdkInt = 0,
      storageRequired = false,
      storageGranted = true,
      notificationsEnabled = false,
      canRequestNotifications = false,
      batteryIgnored = false;

  final int sdkInt;
  final bool storageRequired;
  final bool storageGranted;
  final bool notificationsEnabled;
  final bool canRequestNotifications;
  final bool batteryIgnored;

  bool get storageBlocking => storageRequired && !storageGranted;

  factory PermissionSnapshot.fromMap(Map<dynamic, dynamic> map) {
    bool flag(String key) => map[key] == true;
    return PermissionSnapshot(
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
      storageRequired: flag('storageRequired'),
      storageGranted: flag('storageGranted'),
      notificationsEnabled: flag('notificationsEnabled'),
      canRequestNotifications: flag('canRequestNotifications'),
      batteryIgnored: flag('batteryIgnored'),
    );
  }
}

/// 通过 `yunx/permissions` 调用 MainActivity 的系统权限判断/跳转。
///
/// 单元测试或非 Android 环境没有原生实现，所有方法静默回落到可跳过的默认值。
class PermissionsClient {
  const PermissionsClient();

  static const MethodChannel _channel = MethodChannel('yunx/permissions');

  Future<PermissionSnapshot> status() async {
    try {
      final map = await _channel.invokeMethod<Map<dynamic, dynamic>>('status');
      return map == null
          ? const PermissionSnapshot.fallback()
          : PermissionSnapshot.fromMap(map);
    } catch (_) {
      return const PermissionSnapshot.fallback();
    }
  }

  Future<void> requestNotifications() async {
    await _invoke('requestNotifications');
  }

  Future<void> requestStorage() async {
    await _invoke('requestStorage');
  }

  Future<void> openNotificationSettings() async {
    await _invoke('openNotificationSettings');
  }

  Future<void> openAppDetails() async {
    await _invoke('openAppDetails');
  }

  Future<void> requestBatteryOptimization() async {
    await _invoke('requestBatteryOptimization');
  }

  Future<void> _invoke(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {
      // 非 Android 平台或原生未注册：引导页仍可选择跳过
    }
  }
}
