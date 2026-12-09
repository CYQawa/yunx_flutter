/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/auth/bookmark_repository.dart';
import '../../ui/section_label.dart';
import '../../ui/snackbar.dart';

class BookmarksPage extends StatefulWidget {
  const BookmarksPage({
    super.key,
    required this.repository,
    this.onClose,
    this.onOpenLink,
  });

  final BookmarkRepository repository;

  /// 容器转场由外部打开时，用它关闭当前页。
  final VoidCallback? onClose;

  /// 返回链接；为空时兼容旧的 Navigator.pop(link) 调用。
  final ValueChanged<String>? onOpenLink;

  @override
  State<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends State<BookmarksPage> {
  late Future<List<Bookmark>> _future = widget.repository.all();
  String _category = '全部';

  void _reload() {
    setState(() {
      _future = widget.repository.all();
    });
  }

  Future<void> _add() async {
    final result = await _showAddDialog(context);
    if (result == null) return;
    await widget.repository.insert(
      link: result.link,
      title: result.title,
      category: result.category,
    );
    _reload();
  }

  Future<void> _open(Bookmark bookmark) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.bookmark_outline),
                title: Text(
                  bookmark.displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    if (bookmark.platform.isNotEmpty) bookmark.platform,
                    bookmark.category,
                    if (bookmark.pwd.isNotEmpty) '提取码 ${bookmark.pwd}',
                  ].join(' · '),
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.open_in_new),
                title: const Text('解析此链接'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  final onOpenLink = widget.onOpenLink;
                  if (onOpenLink != null) {
                    onOpenLink(bookmark.link);
                  } else {
                    Navigator.of(context).pop(bookmark.link);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('复制链接'),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: bookmark.link));
                  if (!sheetContext.mounted) return;
                  Navigator.of(sheetContext).pop();
                  if (!mounted) return;
                  showYunxSnackBar(context, '链接已复制');
                },
              ),
              if (bookmark.pwd.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.key_outlined),
                  title: const Text('复制提取码'),
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: bookmark.pwd));
                    if (!sheetContext.mounted) return;
                    Navigator.of(sheetContext).pop();
                    if (!mounted) return;
                    showYunxSnackBar(context, '提取码已复制');
                  },
                ),
              ListTile(
                leading: Icon(
                  bookmark.homePinned ? Icons.home : Icons.add_home_outlined,
                ),
                title: Text(bookmark.homePinned ? '从主页移除' : '添加到主页快捷方式'),
                onTap: () async {
                  await widget.repository.setHomePinned(
                    bookmark.id,
                    !bookmark.homePinned,
                  );
                  if (!sheetContext.mounted) return;
                  Navigator.of(sheetContext).pop();
                  _reload();
                  if (!mounted) return;
                  showYunxSnackBar(
                    context,
                    bookmark.homePinned ? '已从主页移除' : '已添加到主页',
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('编辑收藏'),
                subtitle: const Text('修改标题、链接、分类等信息'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await _edit(bookmark);
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: Theme.of(sheetContext).colorScheme.error,
                ),
                title: Text(
                  '删除收藏',
                  style: TextStyle(
                    color: Theme.of(sheetContext).colorScheme.error,
                  ),
                ),
                onTap: () async {
                  await widget.repository.delete(bookmark.id);
                  if (!sheetContext.mounted) return;
                  Navigator.of(sheetContext).pop();
                  _reload();
                  if (!mounted) return;
                  showYunxSnackBar(context, '已删除收藏');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _edit(Bookmark bookmark) async {
    final result = await _showEditDialog(context, bookmark);
    if (result == null) return;
    await widget.repository.update(
      bookmark.id,
      link: result.link,
      title: result.title,
      platform: result.platform,
      pwd: result.pwd,
      category: result.category,
      // 主页快捷方式自定义文字由原版独立入口维护；这里只编辑收藏正文信息，保留原值。
      homeLabel: bookmark.homeLabel,
    );
    if (!mounted) return;
    _reload();
    showYunxSnackBar(context, '收藏已更新');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('收藏'),
        leading: BackButton(
          onPressed: widget.onClose ?? () => Navigator.maybePop(context),
        ),
        actions: [
          IconButton(
            tooltip: '添加收藏',
            onPressed: _add,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: FutureBuilder<List<Bookmark>>(
        future: _future,
        builder: (context, snapshot) {
          final all = snapshot.data ?? const <Bookmark>[];
          final display = _category == '全部'
              ? all
              : [
                  for (final bookmark in all)
                    if (bookmark.category == _category) bookmark,
                ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: SectionLabel('收藏的网盘链接'),
              ),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final category in [
                      '全部',
                      ...BookmarkRepository.categories,
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(category),
                          selected: _category == category,
                          onSelected: (_) =>
                              setState(() => _category = category),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: display.isEmpty
                    ? Center(
                        child: Text(
                          all.isEmpty ? '还没有收藏' : '该分类下没有收藏',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        itemCount: display.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final bookmark = display[index];
                          final shapes = AppShapes.of(context);
                          return Card(
                            elevation: 0,
                            margin: EdgeInsets.zero,
                            color: theme.colorScheme.surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              borderRadius: shapes.medium,
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor:
                                    theme.colorScheme.secondaryContainer,
                                child: Icon(
                                  Icons.bookmark_outline,
                                  color: theme.colorScheme.onSecondaryContainer,
                                ),
                              ),
                              title: Text(
                                bookmark.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                [
                                  if (bookmark.platform.isNotEmpty)
                                    bookmark.platform,
                                  bookmark.category,
                                  if (bookmark.pwd.isNotEmpty)
                                    '提取码 ${bookmark.pwd}',
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: bookmark.homePinned
                                  ? Icon(
                                      Icons.home,
                                      size: 18,
                                      color: theme.colorScheme.primary,
                                    )
                                  : null,
                              onTap: () => _open(bookmark),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EditResult {
  const _EditResult({
    required this.link,
    required this.title,
    required this.platform,
    required this.pwd,
    required this.category,
  });

  final String link;
  final String title;
  final String platform;
  final String pwd;
  final String category;
}

Future<_EditResult?> _showEditDialog(BuildContext context, Bookmark bookmark) {
  final linkController = TextEditingController(text: bookmark.link);
  final titleController = TextEditingController(text: bookmark.title);
  final platformController = TextEditingController(text: bookmark.platform);
  final pwdController = TextEditingController(text: bookmark.pwd);
  var category = BookmarkRepository.categories.contains(bookmark.category)
      ? bookmark.category
      : BookmarkRepository.categories.first;
  String? linkError;
  return showDialog<_EditResult>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('编辑收藏'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '标题',
                  hintText: '留空则显示链接',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: linkController,
                keyboardType: TextInputType.url,
                minLines: 1,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: '分享链接',
                  hintText: 'https://pan.quark.cn/s/...',
                  border: const OutlineInputBorder(),
                  errorText: linkError,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: platformController,
                decoration: const InputDecoration(
                  labelText: '平台（可选）',
                  hintText: '例如：夸克网盘、哔哩哔哩',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pwdController,
                decoration: const InputDecoration(
                  labelText: '提取码（可选）',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(
                  labelText: '分类',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final item in BookmarkRepository.categories)
                    DropdownMenuItem(value: item, child: Text(item)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => category = value);
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final link = linkController.text.trim();
              if (link.isEmpty) {
                setState(() => linkError = '链接不能为空');
                return;
              }
              Navigator.of(dialogContext).pop(
                _EditResult(
                  link: link,
                  title: titleController.text.trim(),
                  platform: platformController.text.trim(),
                  pwd: pwdController.text.trim(),
                  category: category,
                ),
              );
            },
            child: const Text('保存'),
          ),
        ],
      ),
    ),
  );
}

class _AddResult {
  const _AddResult({
    required this.link,
    required this.title,
    required this.category,
  });

  final String link;
  final String title;
  final String category;
}

Future<_AddResult?> _showAddDialog(BuildContext context) {
  final linkController = TextEditingController();
  final titleController = TextEditingController();
  var category = BookmarkRepository.categories.first;
  return showDialog<_AddResult>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('添加收藏'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: linkController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '分享链接',
                  hintText: 'https://pan.quark.cn/s/...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: '标题（可选）',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(
                  labelText: '分类',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final item in BookmarkRepository.categories)
                    DropdownMenuItem(value: item, child: Text(item)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => category = value);
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final link = linkController.text.trim();
              if (link.isEmpty) return;
              Navigator.of(dialogContext).pop(
                _AddResult(
                  link: link,
                  title: titleController.text.trim(),
                  category: category,
                ),
              );
            },
            child: const Text('保存'),
          ),
        ],
      ),
    ),
  );
}
