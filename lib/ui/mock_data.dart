/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 网盘账号（假数据，接真实数据后由数据库提供）。
class DriveAccount {
  const DriveAccount({
    required this.id,
    required this.name,
    required this.description,
    this.loggedIn = false,
    this.usedBytes = 0,
    this.totalBytes = 0,
  });

  final String id;
  final String name;
  final String description;
  final bool loggedIn;
  final int usedBytes;
  final int totalBytes;

  double get usedRatio => totalBytes == 0 ? 0 : usedBytes / totalBytes;
}

/// 视频平台行。
class VideoPlatformRow {
  const VideoPlatformRow({
    required this.id,
    required this.name,
    this.accountCount = 0,
  });

  final String id;
  final String name;
  final int accountCount;
}

enum TaskStatus { running, paused, done }

/// 下载任务（假数据）。
class MockTask {
  const MockTask({
    required this.fileName,
    required this.status,
    required this.receivedBytes,
    required this.totalBytes,
    this.speedBytes = 0,
  });

  final String fileName;
  final TaskStatus status;
  final int receivedBytes;
  final int totalBytes;
  final int speedBytes;

  double get progress => totalBytes == 0 ? 0 : receivedBytes / totalBytes;
}

/// 首页与各页的示例数据源。
abstract final class MockData {
  static const int totalQuota = 2 * 1024 * 1024 * 1024 * 1024; // 2 TB
  static const int usedQuota = 640 * 1024 * 1024 * 1024; // 640 GB

  static const List<DriveAccount> drives = [
    DriveAccount(
      id: 'quark',
      name: '夸克网盘',
      description: '已登录',
      loggedIn: true,
      usedBytes: 320 * 1024 * 1024 * 1024,
      totalBytes: 1024 * 1024 * 1024 * 1024,
    ),
    DriveAccount(
      id: 'uc',
      name: 'UC 网盘',
      description: '已登录',
      loggedIn: true,
      usedBytes: 12 * 1024 * 1024 * 1024,
      totalBytes: 20 * 1024 * 1024 * 1024,
    ),
    DriveAccount(
      id: 'xunlei',
      name: '迅雷网盘',
      description: '未登录',
    ),
    DriveAccount(id: 'baidu', name: '百度网盘', description: '未登录'),
    DriveAccount(id: 'c139', name: '139 网盘', description: '未登录'),
    DriveAccount(id: 'pan123', name: '123 云盘', description: '未登录'),
    DriveAccount(id: 'pan115', name: '115 网盘', description: '未登录'),
    DriveAccount(id: 'guangya', name: '光鸭云盘', description: '未登录'),
    DriveAccount(id: 'ilanzou', name: '蓝奏云优享版', description: '未登录'),
    DriveAccount(id: 'lanzou', name: '蓝奏云', description: '未登录'),
  ];

  static const List<VideoPlatformRow> videos = [
    VideoPlatformRow(id: 'douyin', name: '抖音'),
    VideoPlatformRow(id: 'xhs', name: '小红书'),
    VideoPlatformRow(id: 'kuaishou', name: '快手'),
    VideoPlatformRow(id: 'weibo', name: '微博'),
    VideoPlatformRow(id: 'acfun', name: 'AcFun'),
    VideoPlatformRow(id: 'bilibili', name: '哔哩哔哩', accountCount: 2),
    VideoPlatformRow(id: 'pixiv', name: 'Pixiv'),
  ];

  static const List<MockTask> tasks = [
    MockTask(
      fileName: 'Ubuntu 24.04 LTS Desktop.iso',
      status: TaskStatus.running,
      receivedBytes: 3 * 1024 * 1024 * 1024,
      totalBytes: 5 * 1024 * 1024 * 1024,
      speedBytes: 8 * 1024 * 1024,
    ),
    MockTask(
      fileName: '演示视频_4K.mp4',
      status: TaskStatus.paused,
      receivedBytes: 420 * 1024 * 1024,
      totalBytes: 1024 * 1024 * 1024,
    ),
    MockTask(
      fileName: '壁纸合集.zip',
      status: TaskStatus.done,
      receivedBytes: 88 * 1024 * 1024,
      totalBytes: 88 * 1024 * 1024,
    ),
  ];
}
