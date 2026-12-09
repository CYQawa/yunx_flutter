/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/navigation/app_top_bar.dart';
import '../../app/navigation/main_tab.dart';
import '../../app/theme/app_shapes.dart';
import '../../data/auth/account_repository.dart';
import '../../data/history/parse_history_repository.dart';
import '../../data/settings/app_settings.dart';
import '../../data/auth/bookmark_repository.dart';
import '../../data/system/deep_links.dart';
import '../bookmarks/bookmarks_page.dart';
import '../history/parse_history_page.dart';
import '../../data/cloud/drive_providers.dart';
import '../../data/network/share_link_parser.dart';
import '../../data/network/video/video_link_parser.dart';
import '../../data/network/video/video_parse_repository.dart';
import 'share_detail_page.dart';
import 'video_result_page.dart';
import '../../ui/platform_logo.dart';
import '../../ui/section_label.dart';
import '../../ui/transitions/yunx_open_container.dart';

class ResolvePage extends StatefulWidget {
  const ResolvePage({
    super.key,
    required this.repository,
    required this.bookmarks,
    this.videoRepository,
    this.history,
    this.incomingLinks,
  });

  final AccountRepository repository;
  final BookmarkRepository bookmarks;

  /// 测试可注入；正式由数据库创建。
  final ParseHistoryRepository? history;

  /// 测试可注入；正式由账号仓库创建。
  final VideoParseRepository? videoRepository;

  /// 外部「打开方式 / 分享到云析」进来的链接队列；由 AppShell 创建。
  final IncomingLinkController? incomingLinks;

  @override
  State<ResolvePage> createState() => _ResolvePageState();
}

class _ResolvePageState extends State<ResolvePage> with WidgetsBindingObserver {
  final _linkController = TextEditingController();
  final _pwdController = TextEditingController();
  late final VideoParseRepository _videoRepository =
      widget.videoRepository ??
      VideoParseRepository(accounts: widget.repository);
  late final ParseHistoryRepository _history =
      widget.history ?? ParseHistoryRepository(widget.repository.database);
  ParsedShare? _parsed;
  DetectedVideoLink? _videoLink;
  late Future<List<Bookmark>> _homeFuture = widget.bookmarks.homePinned();
  String? _clipboardText;
  String? _suggestionText;
  String? _ignoredText;
  bool _clipboardScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.incomingLinks?.addListener(_drainIncomingLink);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _checkClipboard();
        _drainIncomingLink();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled =
        AppSettingsScope.maybeOf(context)?.clipboardSuggestEnabled ?? true;
    if (!enabled) {
      _suggestionText = null;
      _clipboardText = null;
      _clipboardScheduled = false;
    } else if (!_clipboardScheduled) {
      _clipboardScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkClipboard();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkClipboard();
  }

  Future<void> _checkClipboard() async {
    if (!mounted) return;
    final settings = AppSettingsScope.maybeOf(context);
    if (settings != null && !settings.clipboardSuggestEnabled) return;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim() ?? '';
      if (!mounted) return;
      if (text.isEmpty) {
        if (_suggestionText != null) setState(() => _suggestionText = null);
        return;
      }
      if (text == _clipboardText) return;
      _clipboardText = text;
      final video = VideoLinkParser.parse(text);
      final parsed = ShareLinkParser.parse(text);
      if (video == null && parsed == null) {
        if (_suggestionText != null) setState(() => _suggestionText = null);
        return;
      }
      if (text == _ignoredText || text == _linkController.text.trim()) return;
      setState(() => _suggestionText = text);
    } catch (_) {
      // 剪贴板被系统限制时静默失败，不影响手动输入。
    }
  }

  void _applyClipboardSuggestion() {
    final text = _suggestionText;
    if (text == null) return;
    _linkController.text = text;
    _pwdController.clear();
    _onLinkChanged(text);
    setState(() => _suggestionText = null);
    _onResolve();
  }

  void _ignoreClipboardSuggestion() {
    _ignoredText = _suggestionText;
    setState(() => _suggestionText = null);
  }

  /// 消费 AppShell 转来的外部链接：先回到主界面，再填入并自动解析。
  void _drainIncomingLink() {
    final incoming = widget.incomingLinks?.take();
    if (incoming == null || !mounted) return;
    final text = incoming.text.trim();
    if (text.isEmpty) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _linkController.text = text;
    _pwdController.text = incoming.pwd;
    _onLinkChanged(text);
    setState(() {
      _suggestionText = null;
      _ignoredText = text;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_onResolve());
    });
  }

  @override
  void dispose() {
    widget.incomingLinks?.removeListener(_drainIncomingLink);
    WidgetsBinding.instance.removeObserver(this);
    _linkController.dispose();
    _pwdController.dispose();
    super.dispose();
  }

  void _onLinkChanged(String text) {
    final video = VideoLinkParser.parse(text);
    setState(() {
      _videoLink = video;
      _parsed = video == null ? ShareLinkParser.parse(text) : null;
    });
  }

  Widget _bookmarksContainer({
    required Widget Function(VoidCallback open) closedBuilder,
    required ShapeBorder closedShape,
  }) {
    return YunXOpenContainer<String>(
      closedColor: Colors.transparent,
      openColor: Theme.of(context).colorScheme.surface,
      closedShape: closedShape,
      closedBuilder: (context, open) => closedBuilder(open),
      openBuilder: (context, action) => BookmarksPage(
        repository: widget.bookmarks,
        onClose: () => action(),
        onOpenLink: (link) => action(returnValue: link),
      ),
      onClosed: _handleBookmarkLink,
    );
  }

  Widget _historyContainer() {
    return YunXOpenContainer<ParseHistoryEntry>(
      closedColor: Colors.transparent,
      openColor: Theme.of(context).colorScheme.surface,
      closedShape: const CircleBorder(),
      closedBuilder: (context, open) => IconButton(
        icon: const Icon(Icons.history),
        tooltip: '解析历史',
        onPressed: open,
      ),
      openBuilder: (context, action) => ParseHistoryPage(
        repository: _history,
        onClose: () => action(),
        onOpenEntry: (entry) => action(returnValue: entry),
      ),
      onClosed: _handleHistoryEntry,
    );
  }

  Future<void> _handleHistoryEntry(ParseHistoryEntry? entry) async {
    if (!mounted || entry == null || entry.link.trim().isEmpty) return;
    _linkController.text = entry.link;
    _pwdController.text = entry.pwd;
    _onLinkChanged(entry.link);
    await _onResolve();
  }

  Future<void> _handleBookmarkLink(String? link) async {
    if (!mounted) return;
    setState(() => _homeFuture = widget.bookmarks.homePinned());
    if (link == null || link.trim().isEmpty) return;
    _linkController.text = link;
    _pwdController.clear();
    _onLinkChanged(link);
    await _onResolve();
  }

  Future<void> _openShortcut(Bookmark bookmark) async {
    _linkController.text = bookmark.link;
    _pwdController.text = bookmark.pwd;
    _onLinkChanged(bookmark.link);
    await _onResolve();
  }

  Future<void> _onResolve() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final text = _linkController.text;
    final video = _videoLink ?? VideoLinkParser.parse(text);
    if (video != null) {
      await Navigator.of(context).push(
        VideoResultPage.route(
          link: video,
          repository: _videoRepository,
          bookmarks: widget.bookmarks,
          history: _history,
        ),
      );
      return;
    }

    final parsed = ShareLinkParser.parse(text);
    final messenger = ScaffoldMessenger.of(context);

    if (parsed == null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('没识别到支持的链接')));
      return;
    }
    final provider = createDriveProvider(
      parsed.platform,
      repository: widget.repository,
    );
    if (provider == null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${parsed.platform.displayName} 暂未接入')),
        );
      return;
    }
    final accounts = await widget.repository.byPlatform(parsed.platform.name);
    final account = accounts.isEmpty
        ? null
        : accounts.firstWhere((a) => a.isPrimary, orElse: () => accounts.first);
    if (!mounted) return;
    final pwd = _pwdController.text.trim();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ShareDetailPage(
          platform: parsed.platform,
          shareId: parsed.shareId,
          pwd: pwd.isNotEmpty ? pwd : parsed.pwd,
          account: account,
          provider: provider,
          bookmarks: widget.bookmarks,
          history: _history,
          shareUrl: _linkController.text.trim(),
        ),
      ),
    );
    provider.dispose();
  }

  String get _suggestionPlatformName {
    final text = _suggestionText;
    if (text == null) return '';
    return VideoLinkParser.parse(text)?.platform.displayName ??
        ShareLinkParser.parse(text)?.platform.displayName ??
        '';
  }

  String get _suggestionPlatformId {
    final text = _suggestionText;
    if (text == null) return '';
    final video = VideoLinkParser.parse(text);
    if (video != null) return video.platform.id;
    return ShareLinkParser.parse(text)?.platform.name ?? '';
  }

  bool get _suggestionIsVideo {
    final text = _suggestionText;
    return text != null && VideoLinkParser.parse(text) != null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shapes = AppShapes.of(context);
    final canResolve = _linkController.text.trim().isNotEmpty;

    return CustomScrollView(
      slivers: [
        buildTopBar(
          tab: MainTab.resolve,
          actions: [
            _historyContainer(),
            _bookmarksContainer(
              closedShape: const CircleBorder(),
              closedBuilder: (open) => IconButton(
                icon: const Icon(Icons.bookmarks_outlined),
                tooltip: '收藏',
                onPressed: open,
              ),
            ),
          ],
        ),
        SliverToBoxAdapter(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOutCubic,
            child: _suggestionText == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: _ClipboardSuggestionCard(
                      platform: _suggestionPlatformName,
                      platformId: _suggestionPlatformId,
                      isVideo: _suggestionIsVideo,
                      onIgnore: _ignoreClipboardSuggestion,
                      onPaste: _applyClipboardSuggestion,
                    ),
                  ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          sliver: SliverList.list(
            children: [
              Text(
                '粘贴分享链接或口令，一键解析网盘与视频内容',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _linkController,
                onChanged: _onLinkChanged,
                minLines: 3,
                maxLines: 6,
                decoration: InputDecoration(
                  hintText: '例如：网盘分享链接、迅雷口令，或抖音 / 小红书 / 微博等视频链接',
                  border: OutlineInputBorder(borderRadius: shapes.large),
                  prefixIcon: const Icon(Icons.link_outlined),
                  suffixIcon: _linkController.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: '清空',
                          onPressed: () {
                            _linkController.clear();
                            _onLinkChanged('');
                          },
                        ),
                ),
              ),
              if (_videoLink != null) ...[
                const SizedBox(height: 8),
                _VideoParsedHint(link: _videoLink!),
              ] else if (_parsed != null) ...[
                const SizedBox(height: 8),
                _ParsedHint(parsed: _parsed!),
              ],
              const SizedBox(height: 12),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeInOutCubic,
                alignment: Alignment.topCenter,
                child: _videoLink == null
                    ? TextField(
                        controller: _pwdController,
                        maxLines: 1,
                        decoration: InputDecoration(
                          labelText: '提取码（可选）',
                          hintText: '自动识别或手动填写',
                          border: OutlineInputBorder(
                            borderRadius: shapes.large,
                          ),
                          suffixIcon: _pwdController.text.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close),
                                  tooltip: '清空',
                                  onPressed: () =>
                                      setState(_pwdController.clear),
                                ),
                        ),
                      )
                    : const _VideoNoPasswordHint(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: canResolve ? _onResolve : null,
                  child: const Text('开始解析'),
                ),
              ),
              SectionLabel(
                '快捷方式',
                trailing: _bookmarksContainer(
                  closedShape: const StadiumBorder(),
                  closedBuilder: (open) => TextButton.icon(
                    onPressed: open,
                    icon: const Icon(Icons.bookmark_border, size: 16),
                    label: const Text('管理'),
                  ),
                ),
              ),
              FutureBuilder<List<Bookmark>>(
                future: _homeFuture,
                builder: (context, snapshot) {
                  final items = snapshot.data ?? const <Bookmark>[];
                  if (items.isEmpty) {
                    return Card(
                      elevation: 0,
                      color: theme.colorScheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(borderRadius: shapes.large),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Icon(
                              Icons.bookmark_add_outlined,
                              size: 32,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 8),
                            Text('还没有快捷方式', style: theme.textTheme.titleSmall),
                            const SizedBox(height: 4),
                            Text(
                              '把常看的分享链接添加到主页，下次一键直达',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return SizedBox(
                    height: 108,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return SizedBox(
                          width: 96,
                          child: Card(
                            elevation: 0,
                            margin: EdgeInsets.zero,
                            color: theme.colorScheme.surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              borderRadius: shapes.large,
                            ),
                            child: InkWell(
                              borderRadius: shapes.large,
                              onTap: () => _openShortcut(item),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.bookmark,
                                      color: theme.colorScheme.primary,
                                      size: 22,
                                    ),
                                    const Spacer(),
                                    Text(
                                      item.displayTitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 输入框下方的识别结果提示。
class _ClipboardSuggestionCard extends StatelessWidget {
  const _ClipboardSuggestionCard({
    required this.platform,
    required this.platformId,
    required this.isVideo,
    required this.onIgnore,
    required this.onPaste,
  });

  final String platform;
  final String platformId;
  final bool isVideo;
  final VoidCallback onIgnore;
  final VoidCallback onPaste;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ClipboardPlatformIcon(platformId: platformId),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '检测到 $platform ${isVideo ? '视频' : '分享'}链接',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: scheme.onPrimaryContainer),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '是否粘贴到解析框并开始解析？',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(onPressed: onIgnore, child: const Text('忽略')),
                      const SizedBox(width: 4),
                      FilledButton.tonal(
                        onPressed: onPaste,
                        child: const Text('粘贴并解析'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClipboardPlatformIcon extends StatelessWidget {
  const _ClipboardPlatformIcon({required this.platformId});

  final String platformId;

  @override
  Widget build(BuildContext context) {
    final asset = platformLogo(platformId);
    if (asset == null) {
      return Icon(
        Icons.content_paste_go,
        color: Theme.of(context).colorScheme.onPrimaryContainer,
      );
    }
    return Image.asset(
      asset,
      width: 32,
      height: 32,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => Icon(
        Icons.content_paste_go,
        color: Theme.of(context).colorScheme.onPrimaryContainer,
      ),
    );
  }
}

class _VideoParsedHint extends StatelessWidget {
  const _VideoParsedHint({required this.link});

  final DetectedVideoLink link;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final detail = link.isShortLink ? '短链接，解析时自动展开' : link.id;
    return Row(
      children: [
        Icon(Icons.smart_display_outlined, size: 16, color: scheme.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '识别到 ${link.platform.displayName} 视频 · $detail',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _VideoNoPasswordHint extends StatelessWidget {
  const _VideoNoPasswordHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 18, color: scheme.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              '视频链接无需提取码，解析后会直接展示可下载的视频或图片',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ParsedHint extends StatelessWidget {
  const _ParsedHint({required this.parsed});

  final ParsedShare parsed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Row(
      children: [
        Icon(Icons.check_circle, size: 16, color: scheme.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '识别到 ${parsed.platform.displayName} · ${parsed.shareId}'
            '${parsed.pwd == null ? '' : ' · 提取码 ${parsed.pwd}'}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
