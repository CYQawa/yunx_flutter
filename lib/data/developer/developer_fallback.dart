/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'developer_models.dart';

/// 接口不可用时展示的内置开发者列表。
///
/// 最后同步：2026-12-07，来源：
/// http://yunx.cyqawa.os.kg/api/v1/developers
/// 接口恢复后仍以在线数据为准；这里只在首次请求失败且没有任何缓存时兜底。
const List<Developer> developerFallback = [
  Developer(
    id: 'dev_mxaf18do3cf86bb8ae02',
    name: 'CYQawa',
    bio: 'YunX主作者 安卓端开发者 后端开发',
    avatarUrl: 'https://q1.qlogo.cn/g?b=qq&nk=3372731544&s=640',
    qrImage: 'https://esaimg.cdn1.vip/i/6b006b50a6f02_1795189584.webp',
    sortOrder: 0,
  ),
  Developer(
    id: 'dev_mxaf2sube6b641afae79',
    name: '雑魚',
    bio: 'Windows端开发 协作者 可爱的小猫',
    avatarUrl: 'https://q1.qlogo.cn/g?b=qq&nk=3692754827&s=640',
    qrImage: 'https://img.cdn1.vip/i/6b113e72c6cbc_1796292210.webp',
    sortOrder: 10,
  ),
];
