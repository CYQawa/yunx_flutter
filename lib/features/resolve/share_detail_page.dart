/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_shapes.dart';
import '../../data/auth/account_repository.dart';
import '../../data/auth/bookmark_repository.dart';
import '../../data/cloud/drive_provider.dart';
import '../../data/cloud/drive_providers.dart';
import '../../data/network/quark_models.dart';
import '../../data/network/share_platform.dart';
import '../../ui/cloud/cloud_widgets.dart';
import '../../ui/cloud/download_link_views.dart';
import '../../ui/format.dart';
import '../../ui/snackbar.dart';
import '../preview/preview_kind.dart';
import '../preview/preview_page.dart';
import '../../ui/cloud/cloud_folder_picker.dart';

/// 分享详情页（所有网盘共用）：列文件、进文件夹、取直链。
///
/// 对齐原版 `ShareDetailScreen` 的主链路；转存/收藏/预览等能力随后按平台接入。
class ShareDetailPage extends StatefulWidget {
  const ShareDetailPage({
    super.key,
    required this.platform,
    required this.shareId,
    this.pwd,
    this.account,
    this.provider,
    this.bookmarks,
    this.shareUrl,
  });

  final SharePlatform platform;
  final String shareId;
  final String? pwd;

  /// 主账号；null = 游客
  final Account? account;

  /// 测试注入；null 时按平台创建
  final DriveProvider? provider;

  final BookmarkRepository? bookmarks;

  /// 原始分享链接/文案（收藏用）
  final String? shareUrl;

  @override
  State<ShareDetailPage> createState() => _ShareDetailPageState();
}

class _ShareDetailPageState extends State<ShareDetailPage> {
  late final DriveProvider? _provider =
      widget.provider ?? createDriveProvider(widget.platform);

  ShareSession? _session;
  List<ShareFile> _files = const [];
  final List<ShareFile> _path = [];

  bool _loading = true;
  String? _error;
  String? _fetchingFid;

  bool _searchOpen = false;
  final _searchController = TextEditingController();
  String _query = '';

  String? _batchProgress;
  bool _selectionMode = false;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _loadRoot();
  }

  @override
  void dispose() {
    _searchController.dispose();
    if (widget.provider == null) _provider?.dispose();
    super.dispose();
  }

  List<ShareFile> get _displayFiles {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _files;
    return [
      for (final file in _files)
        if (file.name.toLowerCase().contains(q)) file,
    ];
  }

  Future<void> _loadRoot({bool refresh = false}) async {
    final provider = _provider;
    if (provider == null) {
      setState(() {
        _loading = false;
        _error = '${widget.platform.displayName} 的个人网盘与分享解析暂未接入';
      });
      return;
    }
    if (!refresh) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final session = await provider.createShareSession(
        shareId: widget.shareId,
        pwd: widget.pwd,
        account: widget.account,
      );
      final files = await provider.listShareFiles(
        session: session,
        dirFid: provider.rootFid,
        account: widget.account,
      );
      if (!mounted) return;
      setState(() {
        _session = session;
        _files = files;
        _path.clear();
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
    final provider = _provider;
    final session = _session;
    if (provider == null || session == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await provider.listShareFiles(
        session: session,
        dirFid: folder.fid,
        account: widget.account,
      );
      if (!mounted) return;
      setState(() {
        _files = files;
        _path.add(folder);
        _loading = false;
        _query = '';
        _searchController.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _navigateToLevel(int level) async {
    // level 0 = 根目录；1 = 第一层目录
    if (level >= _path.length) return;
    final provider = _provider;
    final session = _session;
    if (provider == null || session == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final keep = _path.sublist(0, level);
      final dirFid = keep.isEmpty ? '0' : keep.last.fid;
      final files = await provider.listShareFiles(
        session: session,
        dirFid: dirFid,
        account: widget.account,
      );
      if (!mounted) return;
      setState(() {
        _path
          ..clear()
          ..addAll(keep);
        _files = files;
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

  Future<void> _goUp() async {
    if (_path.isEmpty) return;
    await _navigateToLevel(_path.length - 1);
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

  Future<void> _downloadSelected() async {
    final provider = _provider;
    final session = _session;
    if (provider == null || session == null) return;
    final selected = _selectedFiles;
    if (selected.isEmpty) return;
    final links = <DownloadLink>[];
    var scanned = 0;
    setState(() => _batchProgress = '正在获取下载直链…');

    Future<void> collect(ShareFile file) async {
      if (links.length >= 200) return;
      if (!file.isDir) {
        setState(() => _batchProgress = '正在获取直链 ${links.length + 1}…');
        try {
          links.add(
            await provider.getShareDownloadLink(
              session: session,
              file: file,
              account: widget.account,
            ),
          );
        } catch (_) {
          // 单个失败不阻断
        }
        return;
      }
      if (scanned >= 200) return;
      scanned++;
      final children = await provider.listShareFiles(
        session: session,
        dirFid: file.fid,
        account: widget.account,
      );
      for (final child in children) {
        if (links.length >= 200) break;
        await collect(child);
      }
    }

    try {
      for (final file in selected) {
        if (links.length >= 200) break;
        await collect(file);
      }
      if (!mounted) return;
      setState(() => _batchProgress = null);
      if (links.isEmpty) {
        showYunxSnackBar(context, '没有取到可用的下载直链');
        return;
      }
      _exitSelection();
      await showFolderLinksSheet(context, links);
    } catch (e) {
      if (!mounted) return;
      setState(() => _batchProgress = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _preview(ShareFile file) async {
    final provider = _provider;
    final session = _session;
    if (provider == null || session == null) return;
    setState(() => _fetchingFid = file.fid);
    try {
      final link = await provider.getShareDownloadLink(
        session: session,
        file: file,
        account: widget.account,
      );
      if (!mounted) return;
      setState(() => _fetchingFid = null);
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
      setState(() => _fetchingFid = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _fetchLink(ShareFile file) async {
    final provider = _provider;
    final session = _session;
    if (provider == null || session == null || _fetchingFid != null) return;
    setState(() => _fetchingFid = file.fid);
    try {
      final link = await provider.getShareDownloadLink(
        session: session,
        file: file,
        account: widget.account,
      );
      if (!mounted) return;
      setState(() {
        _fetchingFid = null;
      });
      await showDownloadLinkDialog(context, link);
    } catch (e) {
      if (!mounted) return;
      setState(() => _fetchingFid = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _fetchFolderLinks(ShareFile folder) async {
    final provider = _provider;
    final session = _session;
    if (provider == null || session == null) return;
    setState(() {
      _batchProgress = '正在读取文件夹…';
    });
    final links = <DownloadLink>[];
    var scanned = 0;
    Future<void> walk(ShareFile dir) async {
      if (links.length >= 200) return;
      final files = await provider.listShareFiles(
        session: session,
        dirFid: dir.fid,
        account: widget.account,
      );
      for (final file in files) {
        if (links.length >= 200) break;
        if (file.isDir) {
          if (scanned < 200) {
            scanned++;
            setState(() => _batchProgress = '正在读取 ${file.name}…');
            await walk(file);
          }
          continue;
        }
        setState(() => _batchProgress = '正在获取直链 ${links.length + 1}…');
        try {
          links.add(
            await provider.getShareDownloadLink(
              session: session,
              file: file,
              account: widget.account,
            ),
          );
        } catch (_) {
          // 单个文件失败不阻断整个文件夹
        }
      }
    }

    try {
      await walk(folder);
      if (!mounted) return;
      setState(() => _batchProgress = null);
      if (links.isEmpty) {
        showYunxSnackBar(context, '没有取到可用的下载直链');
        return;
      }
      await showFolderLinksSheet(context, links);
    } catch (e) {
      if (!mounted) return;
      setState(() => _batchProgress = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _saveToCloud(ShareFile file) async {
    final provider = _provider;
    final session = _session;
    final account = widget.account;
    if (provider == null ||
        session == null ||
        account == null ||
        !provider.supportsShareSave) {
      return;
    }
    final target = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CloudFolderPickerPage(
          provider: provider,
          account: account,
          title: '保存到网盘',
        ),
      ),
    );
    if (target == null) return;
    setState(() => _batchProgress = '正在保存到网盘…');
    try {
      await provider.saveShareFile(
        account: account,
        session: session,
        file: file,
        toDirFid: target,
      );
      if (!mounted) return;
      setState(() => _batchProgress = null);
      showYunxSnackBar(context, '已保存到网盘');
    } catch (e) {
      if (!mounted) return;
      setState(() => _batchProgress = null);
      showYunxSnackBar(context, e.toString());
    }
  }

  Future<void> _addBookmark() async {
    final repo = widget.bookmarks;
    final session = _session;
    if (repo == null || session == null) return;
    final titleController = TextEditingController(text: session.title);
    var category = BookmarkRepository.categories.first;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('收藏分享'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(
                    labelText: '标题',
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
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (result != true || !mounted) return;
    final link = widget.shareUrl?.trim() ?? '';
    if (link.isEmpty) {
      showYunxSnackBar(context, '缺少原始分享链接，无法收藏');
      return;
    }
    await repo.insert(
      link: link,
      title: titleController.text.trim().isEmpty
          ? session.title
          : titleController.text.trim(),
      platform: widget.platform.name,
      pwd: widget.pwd ?? '',
      category: category,
    );
    if (!mounted) return;
    showYunxSnackBar(context, '已收藏到「$category」');
  }

  Future<void> _openActions(ShareFile file) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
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
              if (widget.bookmarks != null)
                ListTile(
                  leading: const Icon(Icons.bookmark_add_outlined),
                  title: const Text('收藏分享'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _addBookmark();
                  },
                ),
              if (!file.isDir && PreviewRules.canPreview(file.name))
                ListTile(
                  leading: const Icon(Icons.visibility_outlined),
                  title: const Text('在线预览'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _preview(file);
                  },
                ),
              if (widget.account != null)
                if (_provider?.supportsShareSave ?? false)
                  ListTile(
                    leading: const Icon(Icons.save_alt),
                    title: const Text('保存到网盘'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _saveToCloud(file);
                    },
                  )
                else if (_provider?.shareSaveUnsupportedReason != null)
                  ListTile(
                    enabled: false,
                    leading: const Icon(Icons.block),
                    title: const Text('暂不支持转存'),
                    subtitle: Text(_provider!.shareSaveUnsupportedReason!),
                  ),
              if (widget.account != null || (_provider?.supportsGuestDownload ?? false))
                ListTile(
                  leading: const Icon(Icons.link),
                  title: const Text('获取下载直链'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    if (file.isDir) {
                      _fetchFolderLinks(file);
                    } else {
                      _fetchLink(file);
                    }
                  },
                )
              else
                ListTile(
                  leading: Icon(
                    Icons.lock_outline,
                    color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                  ),
                  title: const Text('登录后可下载 / 转存'),
                  subtitle: const Text('请先在网盘页登录该账号'),
                  onTap: () => Navigator.of(sheetContext).pop(),
                ),
              ListTile(
                leading: const Icon(Icons.close),
                title: const Text('关闭'),
                onTap: () => Navigator.of(sheetContext).pop(),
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
    final title = _path.isEmpty
        ? (_session?.title.isNotEmpty == true
            ? _session!.title
            : '${widget.platform.displayName}分享')
        : _path.last.name;

    return PopScope(
      canPop: _path.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goUp();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _selectionMode
              ? IconButton(
                  tooltip: '取消选择',
                  onPressed: _exitSelection,
                  icon: const Icon(Icons.close),
                )
              : null,
          title: Text(
            _selectionMode ? '已选 ${_selected.length} 项' : title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: _selectionMode
              ? [
                  TextButton(
                    onPressed: _selectAll,
                    child: const Text('全选'),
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
                    tooltip: '刷新',
                    onPressed: _loading ? null : () => _loadRoot(refresh: true),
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
                child: _ShareSelectionBar(
                  count: _selected.length,
                  canDownload: widget.account != null ||
                      (_provider?.supportsGuestDownload ?? false),
                  onDownload: _downloadSelected,
                ),
              ),
            if (_batchProgress != null)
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
                            Text(_batchProgress!),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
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
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text('返回'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: _loadRoot,
                    child: const Text('重试'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final display = _displayFiles;
    final shapes = AppShapes.of(context);
    return RefreshIndicator(
      onRefresh: () => _loadRoot(refresh: true),
      edgeOffset: 4,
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
                    rootTitle: _session?.title.isNotEmpty == true
                        ? _session!.title
                        : widget.platform.displayName,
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
                  if (widget.account == null) ...[
                    const SizedBox(height: 10),
                    Card(
                      elevation: 0,
                      margin: EdgeInsets.zero,
                      color: theme.colorScheme.secondaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 18,
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                (_provider?.supportsGuestDownload ?? false)
                                    ? (widget.platform == SharePlatform.quark
                                        ? '游客可浏览并下载约 50MB 内的小文件；大文件请在网盘页登录后解析'
                                        : '游客可浏览文件列表，部分分享可直接下载；受限分享请在网盘页登录')
                                    : '游客可浏览文件列表；下载与转存请先在网盘页登录',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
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
                    trailingBusy: _fetchingFid == file.fid,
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
                    onMore: _selectionMode || !file.isDir
                        ? null
                        : () => _openActions(file),
                    onLongPress: _selectionMode
                        ? null
                        : () => _enterSelection(file),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ShareSelectionBar extends StatelessWidget {
  const _ShareSelectionBar({
    required this.count,
    required this.canDownload,
    required this.onDownload,
  });

  final int count;
  final bool canDownload;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = count > 0 && canDownload;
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
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: enabled ? onDownload : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.download_outlined,
                            size: 22,
                            color: enabled
                                ? scheme.primary
                                : scheme.onSurfaceVariant.withValues(alpha: 0.38),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            canDownload ? '下载选中' : '登录后可下载',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: enabled
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant.withValues(alpha: 0.38),
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
