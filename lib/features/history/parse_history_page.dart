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
import '../../data/history/parse_history_repository.dart';
import '../../ui/platform_logo.dart';
import '../../ui/section_label.dart';
import '../../ui/snackbar.dart';

/// 解析历史页。
///
/// 记录只保存在本机：视频展示封面、作者与媒体数量，网盘分享展示文件数与
/// 提取码。支持按标题、作者、平台、链接等搜索，点击记录回到解析页并自动
/// 再次解析。
class ParseHistoryPage extends StatefulWidget {
  const ParseHistoryPage({
    super.key,
    required this.repository,
    this.onClose,
    this.onOpenEntry,
  });

  final ParseHistoryRepository repository;

  /// 由容器转场打开时，用它关闭当前页。
  final VoidCallback? onClose;

  /// 选中一条记录后交给解析页继续处理。
  final ValueChanged<ParseHistoryEntry>? onOpenEntry;

  @override
  State<ParseHistoryPage> createState() => _ParseHistoryPageState();
}

class _ParseHistoryPageState extends State<ParseHistoryPage> {
  late Future<List<ParseHistoryEntry>> _future = widget.repository.all();
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  ParseHistoryKind? _filter;
  bool _searchOpen = false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = widget.repository.all();
    });
  }

  void _toggleSearch() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _query = '';
        _searchController.clear();
      }
    });
    if (_searchOpen) {
      // 等展开动画开始后把焦点交给输入框；这里不用 autofocus，避免页面第一次
      // build 时输入栏还处于收起状态就弹出键盘。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _searchOpen) _searchFocus.requestFocus();
      });
    }
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  void _close() {
    final onClose = widget.onClose;
    if (onClose != null) {
      onClose();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _openEntry(ParseHistoryEntry entry) {
    if (entry.link.trim().isEmpty) {
      showYunxSnackBar(context, '这条记录缺少原始链接');
      return;
    }
    final onOpenEntry = widget.onOpenEntry;
    if (onOpenEntry != null) {
      onOpenEntry(entry);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _confirmClear(int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_sweep_outlined),
        title: const Text('清空解析历史？'),
        content: Text('将删除本机保存的 $count 条解析记录，无法恢复。'),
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
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _searchFocus.unfocus();
    await widget.repository.clear();
    if (!mounted) return;
    setState(() {
      _searchOpen = false;
      _query = '';
      _searchController.clear();
      _future = widget.repository.all();
    });
    showYunxSnackBar(context, '已清空解析历史');
  }

  Future<void> _showActions(ParseHistoryEntry entry) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Row(
                    children: [
                      _HistoryThumb(entry: entry),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.displayTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(sheetContext)
                                  .textTheme
                                  .titleSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${entry.platformName} · ${_absoluteTime(entry.createTime)}',
                              style: Theme.of(sheetContext).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.replay),
                  title: const Text('再次解析'),
                  subtitle: const Text('回到解析页并自动开始'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openEntry(entry);
                  },
                ),
                if (entry.link.trim().isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.copy),
                    title: const Text('复制链接'),
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: entry.link));
                      if (!sheetContext.mounted) return;
                      Navigator.of(sheetContext).pop();
                      if (!mounted) return;
                      showYunxSnackBar(context, '链接已复制');
                    },
                  ),
                if (entry.pwd.trim().isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.key_outlined),
                    title: const Text('复制提取码'),
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: entry.pwd));
                      if (!sheetContext.mounted) return;
                      Navigator.of(sheetContext).pop();
                      if (!mounted) return;
                      showYunxSnackBar(context, '提取码已复制');
                    },
                  ),
                ListTile(
                  leading: Icon(Icons.delete_outline, color: scheme.error),
                  title: Text('删除记录', style: TextStyle(color: scheme.error)),
                  onTap: () async {
                    await widget.repository.delete(entry.id);
                    if (!sheetContext.mounted) return;
                    Navigator.of(sheetContext).pop();
                    if (!mounted) return;
                    _reload();
                    showYunxSnackBar(context, '已删除记录');
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ParseHistoryEntry>>(
      future: _future,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? const <ParseHistoryEntry>[];
        final ready = snapshot.connectionState != ConnectionState.waiting;
        return PopScope(
          canPop: !_searchOpen,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _searchOpen) _toggleSearch();
          },
          child: Scaffold(
            appBar: AppBar(
              title: const Text('解析历史'),
              leading: BackButton(
                onPressed: _searchOpen ? _toggleSearch : _close,
              ),
              actions: [
                IconButton(
                  tooltip: _searchOpen ? '关闭搜索' : '搜索解析历史',
                  onPressed: entries.isEmpty || !ready ? null : _toggleSearch,
                  icon: Icon(_searchOpen ? Icons.search_off : Icons.search),
                ),
                IconButton(
                  tooltip: '清空解析历史',
                  onPressed: entries.isEmpty || !ready
                      ? null
                      : () => _confirmClear(entries.length),
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
              ],
            ),
            body: Column(
              children: [
                _SearchReveal(
                  visible: _searchOpen && entries.isNotEmpty,
                  child: _HistorySearchField(
                    controller: _searchController,
                    focusNode: _searchFocus,
                    query: _query,
                    onChanged: (value) => setState(() => _query = value),
                    onClear: _clearSearch,
                  ),
                ),
                Expanded(child: _buildBody(context, snapshot, entries)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    AsyncSnapshot<List<ParseHistoryEntry>> snapshot,
    List<ParseHistoryEntry> entries,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError) {
      return _ErrorState(onRetry: _reload);
    }
    if (entries.isEmpty) {
      return _EmptyState(onResolve: _close);
    }

    final query = _query.trim().toLowerCase();
    final visible = [
      for (final entry in entries)
        if ((_filter == null || entry.kind == _filter) &&
            _matchesQuery(entry, query))
          entry,
    ];
    final groups = _group(entries: visible);
    final items = <Object>[
      _HistoryHeader(entries: entries),
      _FilterBar(
        selected: _filter,
        onSelected: (kind) => setState(() => _filter = kind),
      ),
      if (query.isNotEmpty && groups.isNotEmpty)
        _SearchSummary(count: visible.length),
      if (groups.isEmpty)
        _NoResults(searching: query.isNotEmpty, onClearSearch: _clearSearch),
      for (final group in groups) ...[
        SectionLabel(
          _dayLabel(group.day),
          trailing: Text(
            '${group.entries.length} 条',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        for (final entry in group.entries) entry,
      ],
    ];

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        if (item is _HistoryHeader) return item;
        if (item is _FilterBar) return item;
        if (item is _NoResults) return item;
        if (item is _SearchSummary) return item;
        if (item is SectionLabel) return item;
        final entry = item as ParseHistoryEntry;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _HistoryCard(
            entry: entry,
            onOpen: () => _openEntry(entry),
            onActions: () => _showActions(entry),
          ),
        );
      },
    );
  }
}

class _SearchReveal extends StatefulWidget {
  const _SearchReveal({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  State<_SearchReveal> createState() => _SearchRevealState();
}

class _SearchRevealState extends State<_SearchReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    reverseDuration: const Duration(milliseconds: 190),
    value: widget.visible ? 1 : 0,
  );
  late bool _keepChild = widget.visible;

  @override
  void didUpdateWidget(covariant _SearchReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) return;
    if (widget.visible) {
      _keepChild = true;
      _controller.forward();
    } else {
      _controller.reverse().whenComplete(() {
        if (mounted && !widget.visible) setState(() => _keepChild = false);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_keepChild) return const SizedBox(width: double.infinity, height: 0);
    return ClipRect(
      child: ExcludeFocus(
        excluding: !widget.visible,
        child: IgnorePointer(
          ignoring: !widget.visible,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final value = Curves.easeOutCubic.transform(_controller.value);
              return Align(
                alignment: Alignment.topCenter,
                heightFactor: value,
                child: Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, (1 - value) * -8),
                    child: child,
                  ),
                ),
              );
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _HistorySearchField extends StatelessWidget {
  const _HistorySearchField({
    required this.controller,
    required this.focusNode,
    required this.query,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    final border = OutlineInputBorder(
      borderRadius: shapes.large,
      borderSide: BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        textInputAction: TextInputAction.search,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: '搜索标题、作者、平台或链接',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: query.isEmpty
              ? null
              : IconButton(
                  tooltip: '清空搜索',
                  onPressed: onClear,
                  icon: const Icon(Icons.close),
                ),
          filled: true,
          fillColor: scheme.surfaceContainerLow,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          border: border,
          enabledBorder: border,
          focusedBorder: OutlineInputBorder(
            borderRadius: shapes.large,
            borderSide: BorderSide(color: scheme.primary, width: 1.5),
          ),
        ),
      ),
    );
  }
}

class _HistoryHeader extends StatelessWidget {
  const _HistoryHeader({required this.entries});

  final List<ParseHistoryEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    final videoCount = entries.where((entry) => entry.isVideo).length;
    final shareCount = entries.length - videoCount;
    final foreground = scheme.onSurface;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: shapes.extraLarge,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primaryContainer, scheme.secondaryContainer],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -12,
            bottom: -22,
            child: Icon(
              Icons.history_rounded,
              size: 128,
              color: foreground.withValues(alpha: 0.08),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: foreground.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.history_rounded,
                        color: foreground,
                        size: 23,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '共 ${entries.length} 条解析记录',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: foreground,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '仅保存在本机，最多保留 200 条',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: foreground.withValues(alpha: 0.72),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _HeaderStat(
                      icon: Icons.smart_display_outlined,
                      label: '视频',
                      value: '$videoCount',
                      foreground: foreground,
                    ),
                    Container(
                      width: 1,
                      height: 28,
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      color: foreground.withValues(alpha: 0.16),
                    ),
                    _HeaderStat(
                      icon: Icons.folder_outlined,
                      label: '网盘',
                      value: '$shareCount',
                      foreground: foreground,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.foreground,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: foreground.withValues(alpha: 0.75)),
        const SizedBox(width: 7),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: foreground.withValues(alpha: 0.75),
          ),
        ),
      ],
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.selected, required this.onSelected});

  final ParseHistoryKind? selected;
  final ValueChanged<ParseHistoryKind?> onSelected;

  @override
  Widget build(BuildContext context) {
    final options = <(String, ParseHistoryKind?)>[
      ('全部', null),
      (ParseHistoryKind.video.label, ParseHistoryKind.video),
      (ParseHistoryKind.share.label, ParseHistoryKind.share),
    ];
    return SizedBox(
      height: 58,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final (label, kind) in options)
            Padding(
              padding: const EdgeInsets.only(right: 8, top: 14),
              child: FilterChip(
                label: Text(label),
                selected: selected == kind,
                onSelected: (_) => onSelected(kind),
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchSummary extends StatelessWidget {
  const _SearchSummary({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
      child: Text(
        '找到 $count 条记录',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.searching, required this.onClearSearch});

  final bool searching;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 32, 8, 24),
      child: Column(
        children: [
          Icon(
            searching ? Icons.search_off : Icons.filter_alt_off_outlined,
            size: 34,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            searching ? '没有匹配的记录' : '该分类下还没有记录',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (searching) ...[
            const SizedBox(height: 4),
            Text(
              '换个关键词试试，或清除搜索查看全部记录',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onClearSearch,
              icon: const Icon(Icons.close, size: 18),
              label: const Text('清除搜索'),
            ),
          ],
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.entry,
    required this.onOpen,
    required this.onActions,
  });

  final ParseHistoryEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    final meta = _metaLine(entry);

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: shapes.largeIncreased,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        onLongPress: onActions,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _HistoryThumb(entry: entry),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _TinyPlatform(entry: entry),
                        const SizedBox(width: 6),
                        Container(
                          width: 3,
                          height: 3,
                          decoration: BoxDecoration(
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.5,
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _clock(entry.createTime),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      entry.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            entry.isVideo
                                ? Icons.person_outline
                                : Icons.folder_open_outlined,
                            size: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: '更多操作',
                visualDensity: VisualDensity.compact,
                onPressed: onActions,
                icon: const Icon(Icons.more_vert, size: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TinyPlatform extends StatelessWidget {
  const _TinyPlatform({required this.entry});

  final ParseHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final logo = platformLogo(entry.platformId);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (logo != null)
          Image.asset(
            logo,
            width: 14,
            height: 14,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          )
        else
          Icon(
            entry.isVideo
                ? Icons.smart_display_outlined
                : Icons.folder_outlined,
            size: 14,
            color: scheme.primary,
          ),
        const SizedBox(width: 4),
        Text(
          entry.platformName.isEmpty
              ? (entry.isVideo ? '视频' : '网盘')
              : entry.platformName,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _HistoryThumb extends StatelessWidget {
  const _HistoryThumb({required this.entry});

  final ParseHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shapes = AppShapes.of(context);
    final logo = platformLogo(entry.platformId);
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primaryContainer, scheme.secondaryContainer],
        ),
      ),
      child: Center(
        child: logo == null
            ? Icon(
                entry.isVideo
                    ? Icons.smart_display_outlined
                    : Icons.folder_outlined,
                size: 27,
                color: scheme.onSurface,
              )
            : Image.asset(
                logo,
                width: 30,
                height: 30,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Icon(
                  entry.isVideo
                      ? Icons.smart_display_outlined
                      : Icons.folder_outlined,
                  size: 27,
                  color: scheme.onSurface,
                ),
              ),
      ),
    );

    return SizedBox(
      width: 64,
      height: 80,
      child: ClipRRect(
        borderRadius: shapes.medium,
        child: Stack(
          fit: StackFit.expand,
          children: [
            fallback,
            if (entry.isVideo && entry.cover.trim().isNotEmpty)
              Image.network(
                _secureUrl(entry.cover),
                fit: BoxFit.cover,
                cacheWidth: 200,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            if (entry.isVideo)
              Positioned(
                left: 5,
                bottom: 5,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                ),
              ),
            if (!entry.isVideo)
              Positioned(
                right: 4,
                bottom: 4,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: scheme.surface.withValues(alpha: 0.82),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.cloud_outlined,
                    size: 11,
                    color: scheme.primary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onResolve});

  final VoidCallback onResolve;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [scheme.primaryContainer, scheme.secondaryContainer],
                ),
              ),
              child: Icon(
                Icons.history_toggle_off_rounded,
                size: 42,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 20),
            Text('还没有解析记录', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              '解析成功的视频和网盘分享会自动保存在这里，方便再次回看。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.tonalIcon(
              onPressed: onResolve,
              icon: const Icon(Icons.link_outlined),
              label: const Text('去解析'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 44, color: scheme.error),
            const SizedBox(height: 12),
            Text('读取解析历史失败', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              '数据库暂时不可用，请稍后重试。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}

class _HistoryGroup {
  const _HistoryGroup(this.day, this.entries);

  final DateTime day;
  final List<ParseHistoryEntry> entries;
}

List<_HistoryGroup> _group({required List<ParseHistoryEntry> entries}) {
  final groups = <_HistoryGroup>[];
  for (final entry in entries) {
    final day = DateTime(
      entry.createTime.year,
      entry.createTime.month,
      entry.createTime.day,
    );
    if (groups.isEmpty || groups.last.day != day) {
      groups.add(_HistoryGroup(day, [entry]));
    } else {
      groups.last.entries.add(entry);
    }
  }
  return groups;
}

bool _matchesQuery(ParseHistoryEntry entry, String query) {
  if (query.isEmpty) return true;
  final haystack = [
    entry.title,
    entry.displayTitle,
    entry.kind.label,
    entry.platformName,
    entry.author,
    entry.link,
    entry.pwd,
    entry.detail,
  ].join('\n').toLowerCase();
  return query
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .every(haystack.contains);
}

String _metaLine(ParseHistoryEntry entry) {
  final parts = <String>[
    if (entry.author.trim().isNotEmpty) entry.author.trim(),
    if (entry.detail.trim().isNotEmpty) entry.detail.trim(),
    if (entry.pwd.trim().isNotEmpty) '提取码 ${entry.pwd.trim()}',
  ];
  return parts.join(' · ');
}

String _clock(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

String _absoluteTime(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

String _dayLabel(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(day.year, day.month, day.day);
  final diff = today.difference(target).inDays;
  if (diff == 0) return '今天';
  if (diff == 1) return '昨天';
  if (diff > 1 && diff < 7) return _weekday(day.weekday);
  if (day.year == now.year) return '${day.month} 月 ${day.day} 日';
  return '${day.year} 年 ${day.month} 月 ${day.day} 日';
}

String _weekday(int weekday) => switch (weekday) {
  DateTime.monday => '星期一',
  DateTime.tuesday => '星期二',
  DateTime.wednesday => '星期三',
  DateTime.thursday => '星期四',
  DateTime.friday => '星期五',
  DateTime.saturday => '星期六',
  _ => '星期日',
};

String _secureUrl(String url) {
  if (url.startsWith('//')) return 'https:$url';
  if (url.startsWith('http://')) return 'https://${url.substring(7)}';
  return url;
}
