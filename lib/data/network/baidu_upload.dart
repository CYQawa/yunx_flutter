/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:convert';
import 'dart:math';

/// 百度上传的纯计算部分（对齐 Android 版 BaiduApi.upload）。
///
/// 4 MiB 一块、逐块 MD5；precreate 里 block_list 是 MD5 十六进制数组的
/// 紧凑 JSON 再按 Java URLEncoder 编码。
class BaiduUploadPlan {
  BaiduUploadPlan._();

  static const int chunkSize = 4 * 1024 * 1024;
  static const int sliceMd5Limit = 256 * 1024;
  static const String defaultAppId = '250528';

  static int blockCount(int fileSize) =>
      max(1, (fileSize + chunkSize - 1) ~/ chunkSize);

  /// 每个块是左闭右开区间 `[start, end)`。
  static List<(int, int)> blockRanges(int fileSize) {
    final count = blockCount(fileSize);
    return [
      for (var i = 0; i < count; i++)
        (i * chunkSize, min(fileSize, (i + 1) * chunkSize)),
    ];
  }

  static String blockListJson(Iterable<String> blockMd5) =>
      jsonEncode([...blockMd5]);

  static String params({
    required String bdstoken,
    String appId = defaultAppId,
  }) => 'channel=chunlei&web=1&app_id=$appId&clienttype=0&bdstoken=$bdstoken';

  static String precreateBody({
    required String path,
    required int size,
    required List<String> blockMd5,
    required String contentMd5,
    required String sliceMd5,
  }) =>
      'path=${encodeComponent(path)}'
      '&isdir=0&size=$size&autoinit=1&rtype=0'
      '&block_list=${encodeComponent(blockListJson(blockMd5))}'
      '&content-md5=$contentMd5&slice-md5=$sliceMd5';

  static String commitBody({
    required String path,
    required int size,
    required String uploadId,
    required List<String> blockMd5,
    required int localMtime,
  }) =>
      'path=${encodeComponent(path)}&isdir=0&size=$size'
      '&uploadid=${encodeComponent(uploadId)}'
      '&block_list=${encodeComponent(blockListJson(blockMd5))}'
      '&rtype=0&local_mtime=$localMtime';

  static String superfileUrl({
    required String server,
    required String params,
    required String path,
    required String uploadId,
    required int partSeq,
  }) =>
      '$server/rest/2.0/pcs/superfile2?$params&method=upload&type=tmpfile'
      '&path=${encodeComponent(path)}&uploadid=$uploadId&partseq=$partSeq';

  static String locateUploadUrl({
    required String bdstoken,
    required String uploadsign,
    String appId = defaultAppId,
  }) {
    final base =
        'https://d.pcs.baidu.com/rest/2.0/pcs/file?channel=chunlei'
        '&web=1&app_id=$appId&clienttype=0&bdstoken=$bdstoken'
        '&method=locateupload&upload_version=2.0';
    if (uploadsign.isEmpty) return base;
    return '$base&uploadsign=${encodeComponent(uploadsign)}';
  }

  /// 与 Kotlin `uploadServers` 一致：只接受 https 且 host 以
  /// `.pcs.baidu.com` 结尾的节点，去重后最多取 3 个。
  static List<String> uploadServers(Map<String, dynamic> json) {
    final servers = <String>{};
    for (final key in const ['servers', 'bak_servers']) {
      final list = json[key];
      if (list is! List) continue;
      for (final item in list) {
        if (item is! Map) continue;
        final raw = '${item['server'] ?? ''}';
        final uri = Uri.tryParse(raw);
        if (uri == null || uri.scheme != 'https') continue;
        final host = uri.host;
        if (!host.endsWith('.pcs.baidu.com')) continue;
        servers.add('https://$host');
        if (servers.length >= 3) return servers.toList();
      }
    }
    final host = '${json['host'] ?? ''}';
    if (servers.isEmpty && host.endsWith('.pcs.baidu.com')) {
      servers.add('https://$host');
    }
    return servers.toList();
  }

  /// Java `URLEncoder.encode(value, "UTF-8")`：空格为 `+`，
  /// 保留 `A-Z a-z 0-9 . - * _`，其余按 UTF-8 百分号编码。
  static String encodeComponent(String value) {
    final buffer = StringBuffer();
    for (final byte in utf8.encode(value)) {
      final keep =
          (byte >= 0x30 && byte <= 0x39) ||
          (byte >= 0x41 && byte <= 0x5A) ||
          (byte >= 0x61 && byte <= 0x7A) ||
          byte == 0x2E ||
          byte == 0x2D ||
          byte == 0x2A ||
          byte == 0x5F;
      if (keep) {
        buffer.writeCharCode(byte);
      } else if (byte == 0x20) {
        buffer.write('+');
      } else {
        buffer.write(
          '%${byte.toRadixString(16).padLeft(2, '0').toUpperCase()}',
        );
      }
    }
    return buffer.toString();
  }
}
