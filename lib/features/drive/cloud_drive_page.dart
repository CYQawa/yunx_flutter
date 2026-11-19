/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/auth/account_repository.dart';
import '../../data/cloud/drive_provider.dart';
import '../../data/network/quark_models.dart';
import '../../data/network/share_platform.dart';
import '../../ui/cloud/cloud_widgets.dart';
import '../../ui/cloud/download_link_views.dart';
import '../../ui/format.dart';
import '../../ui/snackbar.dart';
import '../preview/preview_kind.dart';
import '../preview/preview_page.dart';

/// 个人网盘页（所有网盘共用）：目录浏览、取直链、新建文件夹、重命名、移动、删除、创建分享。
///
/// 对齐原版 `CloudDriveScreen` / 各平台 `*CloudScreen` 的主链路；上传不在本页范围。
class CloudDrivePage extends StatefulWidget {
  const CloudDrivePage({
    super.key,
    required this.provider,
    required this.account,
    required this.platform,
  });

  final DriveProvider provider;
  final Account account;
  final SharePlatform platform;

  @override
  State<CloudDrivePage> createState() => _CloudDrivePageState();
}

class _CloudDrivePageState extends State<CloudDrivePage> {
  List<ShareFile> _files = const [];
  final List<ShareFile> _path = [];
  bool _loading = true;
  String? _error;
  String? _busyMessage;
  bool _selectionMode = false;
  final Set<String> _selected = {};

  bool _searchOpen = false;
  final _searchController = TextEditingController();
  String _query = '';

  DriveProvider get _provider => widget.provider;

  List<ShareFile> get _displayFiles {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _files;
    return [
      for (final file in _files)
        if (file.name.toLowerCase().contains(q)) file,
    ];
  }

  String get _currentFid =>
      _path.isEmpty ? _provider.rootFid : _provider.cloudFolderId(_path.last);

  @override
  void initState() {
    super.initState();
    _loadRoot();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRoot() => _loadDir(_provider.rootFid, const []);

  Future<void> _loadDir(String dirFid, List<ShareFile> path) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await _provider.listCloudFiles(
        account: widget.account,
        dirFid: dirFid,
      );
      if (!mounted) return;
      setState(() {
        _files = files;
        _path
          ..clear()
          ..addAll(path);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _openFolder(ShareFile folder) async {
    await _loadDir(_provider.cloudFolderId(folder), [..._path, folder]);
    if (mounted) {
      setState(() {
        _query = '';
        _searchController.clear();
      });
    }
  }

  Future<void> _goUp() async {
    if (_path.isEmpty) return;
    final parent = _path.length <= 1
        ? _provider.rootFid
        : _provider.cloudFolderId(_path[_path.length - 2]);
    await _loadDir(parent, _path.sublist(0, _path.length - 1));
  }

  Future<void> _navigateToLevel(int level) async {
    if (level >= _path.length) return;
    final keep = _path.sublist(0, level);
    await _loadDir(keptFid(keep, level), keep);
  }

  String keptFid(List<ShareFile> keep, int level) {
    if (level == 0) return _provider.rootFid;
    return _provider.cloudFolderId(keep.last);
  }

  Future<void> _download(ShareFile file) async {
    if (file.isDir) {
      await _downloadFolder(file);
      return;
    }
    setState(() => _busyMessage = '正在获取下载直链…');
    try {
      final link = await _provider.getCloudDownloadLink(
        account: widget.account,
        file: file,
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      await showDownloadLinkDialog(context, link);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _downloadFolder(ShareFile folder) async {
    setState(() => _busyMessage = '正在读取文件夹…');
    final links = <DownloadLink>[];
    var scanned = 0;
    Future<void> walk(ShareFile dir) async {
      if (links.length >= 200) return;
      final files = await _provider.listCloudFiles(
        account: widget.account,
        dirFid: dir.fid,
      );
      for (final file in files) {
        if (links.length >= 200) break;
        if (file.isDir) {
          if (scanned < 200) {
            scanned++;
            setState(() => _busyMessage = '正在读取 ${file.name}…');
            await walk(file);
          }
          continue;
        }
        setState(() => _busyMessage = '正在获取直链 ${links.length + 1}…');
        try {
          links.add(
            await _provider.getCloudDownloadLink(
              account: widget.account,
              file: file,
            ),
          );
        } catch (_) {
          // 单个文件失败不阻断
        }
      }
    }

    try {
      await walk(folder);
      if (!mounted) return;
      setState(() => _busyMessage = null);
      if (links.isEmpty) {
        showYunxSnackBar(context, '没有取到可用的下载直链');
        return;
      }
      await showFolderLinksSheet(context, links);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _preview(ShareFile file) async {
    setState(() => _busyMessage = '正在获取预览直链…');
    try {
      final link = await _provider.getCloudDownloadLink(
        account: widget.account,
        file: file,
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PreviewPage(
            fileName: file.name,
            url: link.url,
            headers: link.cookie.isEmpty
                ? const {}
                : {'Cookie': link.cookie},
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _createFolder() async {
    final name = await _showNameDialog(
      title: '新建文件夹',
      hint: '文件夹名称',
      confirm: '创建',
    );
    if (name == null) return;
    setState(() => _busyMessage = '正在创建文件夹…');
    try {
      await _provider.createFolder(
        account: widget.account,
        parentFid: _currentFid,
        name: name,
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      await _reload();
      if (mounted) showYunxSnackBar(context, '文件夹已创建');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _rename(ShareFile file) async {
    final name = await _showNameDialog(
      title: '重命名',
      hint: '新名称',
      confirm: '保存',
      initial: file.name,
    );
    if (name == null || name == file.name) return;
    setState(() => _busyMessage = '正在重命名…');
    try {
      await _provider.renameFile(
        account: widget.account,
        file: file,
        newName: name,
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      await _reload();
      if (mounted) showYunxSnackBar(context, '已重命名');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _move(ShareFile file) async {
    final target = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _MovePickerPage(
          provider: _provider,
          account: widget.account,
          title: '移动到',
        ),
      ),
    );
    if (target == null) return;
    setState(() => _busyMessage = '正在移动…');
    try {
      await _provider.moveFiles(
        account: widget.account,
        files: [file],
        toDirFid: target,
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      await _reload();
      if (mounted) showYunxSnackBar(context, '已移动');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _delete(ShareFile file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: const Text('删除文件'),
        content: Text(
          '确定删除「${file.name}」吗？'
          '${file.isDir ? '文件夹内的所有内容都会一并删除。' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busyMessage = '正在删除…');
    try {
      await _provider.deleteFiles(
        account: widget.account,
        files: [file],
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      await _reload();
      if (mounted) showYunxSnackBar(context, '已删除');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _share(ShareFile file) async {
    final request = await showDialog<_ShareRequest>(
      context: context,
      builder: (_) => _ShareDialog(
        fileName: file.name,
        options: _provider.shareExpireOptions,
      ),
    );
    if (request == null) return;
    setState(() => _busyMessage = '正在创建分享…');
    try {
      final info = await _provider.createShare(
        account: widget.account,
        files: [file],
        title: file.name,
        withPassword: request.withPassword,
        passcode: request.passcode,
        expiredType: request.expiredType,
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      await _showShareResult(info);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _showShareResult(ShareInfo info) async {
    final text = info.passcode.isEmpty
        ? info.shareUrl
        : '${info.shareUrl}\n提取码：${info.passcode}';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.share),
        title: const Text('分享已创建'),
        content: SelectableText(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              if (!mounted) return;
              showYunxSnackBar(context, '分享链接已复制');
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('复制'),
          ),
        ],
      ),
    );
  }

  Future<String?> _showNameDialog({
    required String title,
    required String hint,
    required String confirm,
    String initial = '',
  }) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: hint,
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            final name = value.trim();
            if (name.isNotEmpty) Navigator.of(dialogContext).pop(name);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) Navigator.of(dialogContext).pop(name);
            },
            child: Text(confirm),
          ),
        ],
      ),
    );
  }

  void _enterSelection(ShareFile file) {
    setState(() {
      _selectionMode = true;
      _selected
        ..clear()
        ..add(file.fid);
    });
  }

  void _toggleSelection(ShareFile file) {
    setState(() {
      if (!_selected.remove(file.fid)) _selected.add(file.fid);
      if (_selected.isEmpty) _selectionMode = false;
    });
  }

  void _exitSelection() {
    setState(() {
      _selectionMode = false;
      _selected.clear();
    });
  }

  void _selectAll() {
    setState(() {
      _selected
        ..clear()
        ..addAll(_displayFiles.map((file) => file.fid));
    });
  }

  List<ShareFile> get _selectedFiles =>
      [for (final file in _files) if (_selected.contains(file.fid)) file];

  Future<void> _downloadMany(List<ShareFile> files) async {
    if (files.isEmpty) return;
    setState(() => _busyMessage = '正在获取下载直链…');
    final links = <DownloadLink>[];
    var scanned = 0;

    Future<void> collect(ShareFile file) async {
      if (links.length >= 200) return;
      if (!file.isDir) {
        setState(() => _busyMessage = '正在获取直链 ${links.length + 1}…');
        try {
          links.add(
            await _provider.getCloudDownloadLink(
              account: widget.account,
              file: file,
            ),
          );
        } catch (_) {
          // 单个失败不阻断
        }
        return;
      }
      if (scanned >= 200) return;
      scanned++;
      final children = await _provider.listCloudFiles(
        account: widget.account,
        dirFid: _provider.cloudFolderId(file),
      );
      for (final child in children) {
        if (links.length >= 200) break;
        await collect(child);
      }
    }

    try {
      for (final file in files) {
        if (links.length >= 200) break;
        await collect(file);
      }
      if (!mounted) return;
      setState(() => _busyMessage = null);
      if (links.isEmpty) {
        showYunxSnackBar(context, '没有取到可用的下载直链');
        return;
      }
      _exitSelection();
      await showFolderLinksSheet(context, links);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _shareMany(List<ShareFile> files) async {
    if (files.isEmpty || !_provider.supportsShareCreate) return;
    final request = await showDialog<_ShareRequest>(
      context: context,
      builder: (_) => _ShareDialog(
        fileName: files.length == 1
            ? files.first.name
            : '已选择 ${files.length} 项',
        options: _provider.shareExpireOptions,
      ),
    );
    if (request == null) return;
    setState(() => _busyMessage = '正在创建分享…');
    try {
      final info = await _provider.createShare(
        account: widget.account,
        files: files,
        title: files.length == 1 ? files.first.name : '分享文件',
        withPassword: request.withPassword,
        passcode: request.passcode,
        expiredType: request.expiredType,
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      _exitSelection();
      await _showShareResult(info);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _moveMany(List<ShareFile> files) async {
    if (files.isEmpty) return;
    final target = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _MovePickerPage(
          provider: _provider,
          account: widget.account,
          title: '移动到',
        ),
      ),
    );
    if (target == null) return;
    setState(() => _busyMessage = '正在移动…');
    try {
      await _provider.moveFiles(
        account: widget.account,
        files: files,
        toDirFid: target,
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      _exitSelection();
      await _reload();
      if (mounted) showYunxSnackBar(context, '已移动');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _deleteMany(List<ShareFile> files) async {
    if (files.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: const Text('删除文件'),
        content: Text(
          files.length == 1
              ? '确定删除「${files.first.name}」吗？'
              : '确定删除已选择的 ${files.length} 项吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busyMessage = '正在删除…');
    try {
      await _provider.deleteFiles(
        account: widget.account,
        files: files,
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      _exitSelection();
      await _reload();
      if (mounted) showYunxSnackBar(context, '已删除');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyMessage = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _reload() async {
    final keep = [..._path];
    await _loadDir(_currentFid, keep);
  }

  Future<void> _openActions(ShareFile file) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: CloudFileLeading(file: file, size: 48),
                title: Text(
                  file.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  file.isDir ? '文件夹' : formatBytes(file.size),
                ),
              ),
              const Divider(),
              if (!file.isDir && PreviewRules.canPreview(file.name))
                ListTile(
                  leading: const Icon(Icons.visibility_outlined),
                  title: const Text('在线预览'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _preview(file);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('获取下载直链'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _download(file);
                },
              ),
              if (_provider.supportsShareCreate)
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: const Text('创建分享'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _share(file);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.drive_file_move_outlined),
                title: const Text('移动到'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _move(file);
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('重命名'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _rename(file);
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: Theme.of(sheetContext).colorScheme.error,
                ),
                title: Text(
                  '删除',
                  style: TextStyle(
                    color: Theme.of(sheetContext).colorScheme.error,
                  ),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _delete(file);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: _selectionMode
            ? IconButton(
                tooltip: '取消选择',
                onPressed: _exitSelection,
                icon: const Icon(Icons.close),
              )
            : null,
        title: Text(
          _selectionMode
              ? '已选 ${_selected.length} 项'
              : widget.platform.displayName,
        ),
        actions: _selectionMode
            ? [
                TextButton(
                  onPressed: _selectAll,
                  child: const Text('全选'),
                ),
                IconButton(
                  tooltip: '删除选中',
                  onPressed: _selected.isEmpty
                      ? null
                      : () => _deleteMany(_selectedFiles),
                  icon: const Icon(Icons.delete_outline),
                ),
              ]
            : [
                IconButton(
                  tooltip: _searchOpen ? '关闭搜索' : '搜索文件',
                  onPressed: () => setState(() => _searchOpen = !_searchOpen),
                  icon: Icon(
                    Icons.search,
                    color: _searchOpen ? theme.colorScheme.primary : null,
                  ),
                ),
                IconButton(
                  tooltip: '新建',
                  onPressed: _createFolder,
                  icon: const Icon(Icons.add),
                ),
                IconButton(
                  tooltip: '刷新',
                  onPressed: _loading ? null : _reload,
                  icon: const Icon(Icons.refresh),
                ),
              ],
      ),
      body: Stack(
        children: [
          _buildBody(theme),
          if (_selectionMode)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _CloudSelectionBar(
                count: _selected.length,
                supportsShare: _provider.supportsShareCreate,
                onDownload: () => _downloadMany(_selectedFiles),
                onShare: () => _shareMany(_selectedFiles),
                onMove: () => _moveMany(_selectedFiles),
                onDelete: () => _deleteMany(_selectedFiles),
              ),
            ),
          if (_busyMessage != null)
            Positioned.fill(
              child: ColoredBox(
                color: theme.colorScheme.scrim.withValues(alpha: 0.32),
                child: Center(
                  child: Card(
                    elevation: 3,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 14),
                          Text(_busyMessage!),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 48,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _loadRoot, child: const Text('重试')),
            ],
          ),
        ),
      );
    }

    final display = _displayFiles;
    final shapes = AppShapes.of(context);
    return RefreshIndicator(
      onRefresh: _reload,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _query.isEmpty
                              ? '共 ${_files.length} 项'
                              : '匹配 ${display.length} / ${_files.length} 项',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (_path.isNotEmpty)
                        TextButton.icon(
                          onPressed: _goUp,
                          icon: const Icon(Icons.arrow_upward, size: 18),
                          label: const Text('上一级'),
                        ),
                    ],
                  ),
                  CloudCrumbBar(
                    rootTitle: widget.platform.displayName,
                    pathNames: [for (final dir in _path) dir.name],
                    onNavigate: _navigateToLevel,
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                    child: !_searchOpen
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: TextField(
                              controller: _searchController,
                              autofocus: true,
                              onChanged: (value) => setState(() => _query = value),
                              decoration: InputDecoration(
                                hintText: '搜索当前目录文件',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: _query.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: '清空',
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() => _query = '');
                                        },
                                        icon: const Icon(Icons.close),
                                      ),
                                border: OutlineInputBorder(
                                  borderRadius: shapes.large,
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
          if (display.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  _files.isEmpty ? '这个目录是空的' : '没有匹配的文件',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, _selectionMode ? 96 : 32),
              sliver: SliverList.separated(
                itemCount: display.length,
                separatorBuilder: (_, _) => const SizedBox(height: 3),
                itemBuilder: (context, index) {
                  final file = display[index];
                  return CloudFileRow(
                    file: file,
                    shape: shapes.listGroup(index, display.length),
                    selected: _selected.contains(file.fid),
                    showCheckbox: _selectionMode,
                    onTap: () {
                      if (_selectionMode) {
                        _toggleSelection(file);
                      } else if (file.isDir) {
                        _openFolder(file);
                      } else {
                        _openActions(file);
                      }
                    },
                    onLongPress: _selectionMode
                        ? null
                        : () => _enterSelection(file),
                    onMore: _selectionMode ? null : () => _openActions(file),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _CloudSelectionBar extends StatelessWidget {
  const _CloudSelectionBar({
    required this.count,
    required this.supportsShare,
    required this.onDownload,
    required this.onShare,
    required this.onMove,
    required this.onDelete,
  });

  final int count;
  final bool supportsShare;
  final VoidCallback onDownload;
  final VoidCallback onShare;
  final VoidCallback onMove;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Material(
          elevation: 4,
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                _action(
                  context,
                  icon: Icons.download_outlined,
                  label: '下载',
                  onTap: count == 0 ? null : onDownload,
                ),
                if (supportsShare)
                  _action(
                    context,
                    icon: Icons.share_outlined,
                    label: '分享',
                    onTap: count == 0 ? null : onShare,
                  ),
                _action(
                  context,
                  icon: Icons.drive_file_move_outlined,
                  label: '移动',
                  onTap: count == 0 ? null : onMove,
                ),
                _action(
                  context,
                  icon: Icons.delete_outline,
                  label: '删除',
                  color: scheme.error,
                  onTap: count == 0 ? null : onDelete,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _action(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    Color? color,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = onTap == null
        ? scheme.onSurfaceVariant.withValues(alpha: 0.38)
        : (color ?? scheme.primary);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: foreground),
              const SizedBox(height: 2),
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: foreground,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 移动目标选择：只展示文件夹，点「移动到此处」返回当前目录 fid。
class _MovePickerPage extends StatefulWidget {
  const _MovePickerPage({
    required this.provider,
    required this.account,
    required this.title,
  });

  final DriveProvider provider;
  final Account account;
  final String title;

  @override
  State<_MovePickerPage> createState() => _MovePickerPageState();
}

class _MovePickerPageState extends State<_MovePickerPage> {
  List<ShareFile> _folders = const [];
  final List<ShareFile> _path = [];
  bool _loading = true;
  String? _error;

  String get _currentFid =>
      _path.isEmpty
          ? widget.provider.rootFid
          : widget.provider.cloudFolderId(_path.last);

  @override
  void initState() {
    super.initState();
    _load(widget.provider.rootFid, const []);
  }

  Future<void> _load(String dirFid, List<ShareFile> path) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await widget.provider.listCloudFiles(
        account: widget.account,
        dirFid: dirFid,
      );
      if (!mounted) return;
      setState(() {
        _folders = [for (final file in files) if (file.isDir) file];
        _path
          ..clear()
          ..addAll(path);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shapes = AppShapes.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_currentFid),
            child: const Text('移动到此处'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: CloudCrumbBar(
                        rootTitle: '我的网盘',
                        pathNames: [for (final dir in _path) dir.name],
                        onNavigate: (level) {
                          final keep = _path.sublist(0, level);
                          _load(
                            level == 0
                                ? widget.provider.rootFid
                                : keep.last.fid,
                            keep,
                          );
                        },
                      ),
                    ),
                    Expanded(
                      child: _folders.isEmpty
                          ? Center(
                              child: Text(
                                '当前目录没有子文件夹',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _folders.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 3),
                              itemBuilder: (context, index) {
                                final folder = _folders[index];
                                return CloudFileRow(
                                  file: folder,
                                  shape: shapes.listGroup(
                                    index,
                                    _folders.length,
                                  ),
                                  onTap: () => _load(
                                    widget.provider.cloudFolderId(folder),
                                    [..._path, folder],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
    );
  }
}

class _ShareRequest {
  const _ShareRequest({
    required this.withPassword,
    required this.passcode,
    required this.expiredType,
  });

  final bool withPassword;
  final String passcode;
  final int expiredType;
}

/// 创建分享弹窗：标题固定为文件名，提取码与有效期按平台档位选择。
class _ShareDialog extends StatefulWidget {
  const _ShareDialog({required this.fileName, required this.options});

  final String fileName;
  final List<ShareExpireOption> options;

  @override
  State<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<_ShareDialog> {
  static const _chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final _random = Random();
  late final _passcodeController = TextEditingController(
    text: List.generate(
      4,
      (_) => _chars[_random.nextInt(_chars.length)],
    ).join(),
  );
  bool _withPassword = true;
  late int _expiredType = widget.options.isEmpty ? 1 : widget.options.first.value;

  @override
  void dispose() {
    _passcodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('创建分享'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.fileName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('设置提取码'),
              value: _withPassword,
              onChanged: (value) => setState(() => _withPassword = value),
            ),
            if (_withPassword)
              TextField(
                controller: _passcodeController,
                maxLength: 4,
                decoration: const InputDecoration(
                  labelText: '提取码',
                  border: OutlineInputBorder(),
                  counterText: '',
                ),
              ),
            const SizedBox(height: 12),
            Text('有效期', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in widget.options)
                  ChoiceChip(
                    label: Text(option.label),
                    selected: _expiredType == option.value,
                    onSelected: (_) =>
                        setState(() => _expiredType = option.value),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            if (_withPassword && _passcodeController.text.trim().length != 4) {
              showYunxSnackBar(context, '提取码需要 4 位');
              return;
            }
            Navigator.of(context).pop(
              _ShareRequest(
                withPassword: _withPassword,
                passcode: _withPassword ? _passcodeController.text.trim() : '',
                expiredType: _expiredType,
              ),
            );
          },
          child: const Text('创建'),
        ),
      ],
    );
  }
}
