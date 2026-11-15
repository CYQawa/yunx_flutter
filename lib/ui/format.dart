/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

const _units = ['B', 'KB', 'MB', 'GB', 'TB'];

/// 1024 进制换算，保留一位小数（不足 10 时）。
String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < _units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = value >= 10 || unit == 0
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$text ${_units[unit]}';
}

String formatSpeed(int bytesPerSecond) => '${formatBytes(bytesPerSecond)}/s';

String formatPercent(double ratio) => '${(ratio * 100).clamp(0, 100).toStringAsFixed(0)}%';

/// 剩余时间，格式与 Android 版一致（秒 / 分秒 / 时分）。
String formatRemain(int millis) {
  if (millis < 0) return '计算中';
  final sec = millis ~/ 1000;
  if (sec < 60) return '$sec秒';
  if (sec < 3600) return '${sec ~/ 60}分${sec % 60}秒';
  return '${sec ~/ 3600}时${(sec % 3600) ~/ 60}分';
}
