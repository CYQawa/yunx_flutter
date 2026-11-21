/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// 解析服务端时间。服务端是 ISO-8601（带/不带毫秒、带/不带时区），
/// 没有时区的字符串按本机时间解释，与 Kotlin SimpleDateFormat 的默认行为一致。
DateTime? parseAnnouncementTime(String? raw) {
  final text = raw?.trim();
  if (text == null || text.isEmpty) return null;
  try {
    return DateTime.parse(text);
  } catch (_) {
    return null;
  }
}

/// 相对时间：刚刚 / N 分钟前 / N 小时前 / N 天前 / yyyy-MM-dd。
String relativeTime(DateTime? time, {DateTime? now}) {
  if (time == null) return '';
  final current = now ?? DateTime.now();
  final diff = current.difference(time.toLocal());
  if (diff.isNegative) return '刚刚';
  if (diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays < 7) return '${diff.inDays} 天前';
  return formatAnnouncementDate(time.toLocal());
}

/// yyyy-MM-dd HH:mm，本地时区。
String formatAnnouncementDateTime(DateTime? time) {
  if (time == null) return '';
  final local = time.toLocal();
  final date = formatAnnouncementDate(local);
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$date $hour:$minute';
}

/// yyyy-MM-dd，本地时区。
String formatAnnouncementDate(DateTime time) {
  final local = time.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
}
