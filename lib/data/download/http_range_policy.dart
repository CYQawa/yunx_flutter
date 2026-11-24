/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

/// HTTP `Content-Range` 解析结果。
class HttpContentRange {
  const HttpContentRange({
    required this.start,
    required this.end,
    required this.total,
  });

  final int start;
  final int end;
  final int? total;

  int get length => end - start + 1;

  static final _pattern = RegExp(r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$');

  static HttpContentRange? parse(String? value) {
    if (value == null) return null;
    final match = _pattern.firstMatch(value.trim());
    if (match == null) return null;
    final start = int.tryParse(match.group(1)!);
    final end = int.tryParse(match.group(2)!);
    if (start == null || end == null || start < 0 || end < start) {
      return null;
    }
    final rawTotal = match.group(3)!;
    final total = rawTotal == '*' ? null : int.tryParse(rawTotal);
    if (total != null && (total <= 0 || end >= total)) return null;
    return HttpContentRange(start: start, end: end, total: total);
  }

  bool matches(int expectedStart, int expectedEnd) =>
      start == expectedStart && end == expectedEnd;
}
