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

String _two(int value) => value.toString().padLeft(2, '0');

/// 各网盘时间字段格式不统一，解析成毫秒时间戳；无法识别返回 null。
int? parseModifyTimeMillis(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;

  if (RegExp(r'^\d+$').hasMatch(text)) {
    final value = int.tryParse(text);
    if (value == null) return null;
    return switch (text.length) {
      13 => value,
      10 => value * 1000,
      14 => DateTime.tryParse(
          '${text.substring(0, 4)}-${text.substring(4, 6)}-${text.substring(6, 8)} '
          '${text.substring(8, 10)}:${text.substring(10, 12)}:${text.substring(12, 14)}',
        )?.millisecondsSinceEpoch,
      _ => value > 100000000000 ? value : value * 1000,
    };
  }

  var work = text.replaceFirst('T', ' ');
  String? zone;
  if (work.toUpperCase().endsWith('Z')) {
    zone = 'UTC';
    work = work.substring(0, work.length - 1);
  } else {
    final match = RegExp(r'([+-]\d{2}:?\d{2})$').firstMatch(work);
    if (match != null) {
      zone = match.group(1);
      work = work.substring(0, match.start);
    }
  }
  final body = work.split('.').first.trim();
  final parsed = DateTime.tryParse(zone == null ? body : '$body $zone');
  if (parsed != null) return parsed.millisecondsSinceEpoch;
  return DateTime.tryParse(body.replaceAll('/', '-'))?.millisecondsSinceEpoch;
}

/// 文件修改时间展示：今年内 `MM-dd HH:mm`，跨年 `yyyy-MM-dd`，无法解析为空串。
String formatModifyTime(String raw) {
  final millis = parseModifyTimeMillis(raw);
  if (millis == null || millis <= 0) return '';
  final time = DateTime.fromMillisecondsSinceEpoch(millis);
  final now = DateTime.now();
  if (time.year == now.year) {
    return '${_two(time.month)}-${_two(time.day)} ${_two(time.hour)}:${_two(time.minute)}';
  }
  return '${time.year}-${_two(time.month)}-${_two(time.day)}';
}

/// 剩余时间，格式与 Android 版一致（秒 / 分秒 / 时分）。
String formatRemain(int millis) {
  if (millis < 0) return '计算中';
  final sec = millis ~/ 1000;
  if (sec < 60) return '$sec秒';
  if (sec < 3600) return '${sec ~/ 60}分${sec % 60}秒';
  return '${sec ~/ 3600}时${(sec % 3600) ~/ 60}分';
}
