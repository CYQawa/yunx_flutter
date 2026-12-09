/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';

/// 一个可在系统「打开方式」里独立启停的深链接注册项。
///
/// [id] 必须与 Android `MainActivity` 里的 alias 映射逐字一致；清单里的
/// intent-filter 不能运行时修改，因此每项对应一个 activity-alias。
enum LinkOpenTarget {
  quark('quark', '夸克网盘', 'pan.quark.cn/s/…'),
  uc('uc', 'UC 网盘', 'drive.uc.cn/s/…'),
  xunlei('xunlei', '迅雷网盘', 'pan.xunlei.com/s/…'),
  baidu('baidu', '百度网盘', 'pan.baidu.com/s/…'),
  c139('c139', '139 网盘', 'yun.139.com/shareweb/…'),
  pan123('pan123', '123 云盘', 'www.123pan.com/s/…'),
  pan115('pan115', '115 网盘', '115.com/s/…'),
  guangya('guangya', '光鸭云盘', 'www.guangyapan.com/s/…'),
  lanzou('lanzou', '蓝奏云 / 优享版', 'lanzou*.com / ilanzou.com'),
  video('video', '视频平台链接', '抖音、快手、B站、微博、小红书等'),
  yunx('yunx', '云析专用协议', 'yunx://resolve?url=…'),
  share('share', '分享到云析', '在其它应用分享一段文本 / 链接'),
  processText('processText', '选中文字解析', '长按选中文字 → 用云析解析');

  const LinkOpenTarget(this.id, this.label, this.sample);

  final String id;
  final String label;
  final String sample;
}

/// 链接唤起的原生设置桥。
///
/// 开关落在 Android SharedPreferences，由 MainActivity 直接启停 activity-alias；
/// Flutter 只负责展示与转发。这样冷启动时系统在 Flutter 初始化前就能拿到正确的
/// 链接归属，不依赖 Drift 数据库。
class LinkOpenService {
  const LinkOpenService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('yunx/link_open');

  final MethodChannel _channel;

  Future<Map<String, bool>> status() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('status');
      if (raw == null) return const {};
      return {
        for (final target in LinkOpenTarget.values)
          target.id: raw[target.id] != false,
      };
    } catch (_) {
      return const {};
    }
  }

  Future<bool> setEnabled(String id, bool enabled) async {
    try {
      final ok = await _channel.invokeMethod<bool>('setEnabled', {
        'id': id,
        'enabled': enabled,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openSystemSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openSettings') ?? false;
    } catch (_) {
      return false;
    }
  }
}
