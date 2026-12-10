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
import 'package:webview_flutter/webview_flutter.dart';

import '../../app/theme/app_motion.dart';
import '../../core/platform.dart';
import '../../data/auth/account_repository.dart';
import '../../data/auth/bookmark_repository.dart';
import '../../data/download/download_models.dart';
import '../../data/history/parse_history_repository.dart';
import '../../data/log/app_log.dart';
import '../../data/network/video/video_download.dart';
import '../../data/network/video/video_link_parser.dart';
import '../../data/network/video/video_models.dart';
import '../../data/network/video/video_parse_repository.dart';
import '../../data/network/video/video_platform.dart';
import '../../features/download/download_controller.dart';
import '../../ui/format.dart';
import '../../ui/platform_logo.dart';
import '../../ui/snackbar.dart';
import '../login/login_registry.dart';
import '../login/manual_cookie_page.dart';
import '../login/web_login_page.dart';
import '../player/media_playback_source.dart';
import '../player/media_player_page.dart';
import '../player/media_player_view.dart';
import 'video_webview_runner.dart';

/// 视频解析结果页。
///
/// 七个平台共用一个页面：加载时按平台展示品牌色和进度提示，成功后按「视频卡片 /
/// 图片网格」组织，所有下载入口都走统一下载队列；视频可在结果页直接在线播放。
class VideoResultPage extends StatefulWidget {
  const VideoResultPage({
    super.key,
    required this.link,
    required this.repository,
    this.bookmarks,
    this.history,
    this.onDownload,
    this.playerBuilder,
  });

  final DetectedVideoLink link;
  final VideoParseRepository repository;
  final BookmarkRepository? bookmarks;
  final ParseHistoryRepository? history;

  /// 测试或外部调用方可注入下载动作；为空时使用全局 [DownloadScope]。
  final Future<void> Function(List<DownloadRequest> requests)? onDownload;

  /// 测试注入假播放器，避免 Widget 测试加载 native media_kit。
  final MediaPlayerBuilder? playerBuilder;

  static Route<void> route({
    required DetectedVideoLink link,
    required VideoParseRepository repository,
    BookmarkRepository? bookmarks,
    ParseHistoryRepository? history,
  }) {
    return MaterialPageRoute<void>(
      builder: (_) => VideoResultPage(
        link: link,
        repository: repository,
        bookmarks: bookmarks,
        history: history,
      ),
    );
  }

  @override
  State<VideoResultPage> createState() => _VideoResultPageState();
}

class _VideoResultPageState extends State<VideoResultPage> {
  VideoParseResult? _result;
  VideoParseException? _error;
  Account? _account;
  bool _loading = true;
  bool _downloading = false;
  WebViewController? _webController;
  FlutterVideoWebViewRunner? _webRunner;

  VideoPlatform get _platform => widget.link.platform;

  @override
  void initState() {
    super.initState();
    if (_platform == VideoPlatform.douyin && videoWebViewAvailable) {
      _webController = WebViewController();
      _webRunner = FlutterVideoWebViewRunner(controller: _webController!);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    Account? account;
    try {
      account = await widget.repository.accountFor(_platform);
      final result = await widget.repository.parseLink(
        widget.link,
        webView: _webRunner,
      );
      if (!mounted) return;
      setState(() {
        _account = account;
        _result = result;
        _loading = false;
      });
      await _recordHistory(result);
    } on VideoParseException catch (error) {
      if (!mounted) return;
      setState(() {
        _account = account;
        _error = error;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _account = account;
        _error = VideoParseException(
          VideoParseErrorKind.unknown,
          '解析失败，请稍后重试',
          cause: error,
        );
        _loading = false;
      });
    }
  }

  Future<void> _recordHistory(VideoParseResult result) async {
    final history = widget.history;
    if (history == null) return;
    try {
      await history.recordVideo(result: result, detected: widget.link);
    } catch (error) {
      // 历史写入失败不能影响已经展示的解析结果。
      AppLog.instance.warning('写入视频解析历史失败：$error');
    }
  }

  Future<void> _login() async {
    final spec = loginSpecFor(_platform.accountPlatform);
    if (spec == null) {
      showYunxSnackBar(context, '${_platform.displayName} 暂不支持登录');
      return;
    }
    final page = spec.copy.manualOnly || !AppPlatform.supportsWebView
        ? ManualCookiePage(spec: spec)
        : WebLoginPage(spec: spec);
    final result = await Navigator.of(context)
        .push<LoginResult>(MaterialPageRoute(builder: (_) => page));
    if (result == null || !mounted) return;
    final existing = await widget.repository.accounts.byPlatform(
      _platform.accountPlatform,
    );
    final id = existing.isEmpty
        ? '${_platform.accountPlatform}:${DateTime.now().millisecondsSinceEpoch}'
        : existing
              .firstWhere(
                (account) => account.isPrimary,
                orElse: () => existing.first,
              )
              .id;
    await widget.repository.accounts.upsert(
      id: id,
      platform: _platform.accountPlatform,
      nickname: result.nickname,
      kind: CredentialKind.cookie,
      credential: result.credential,
    );
    if (!mounted) return;
    showYunxSnackBar(context, '登录成功，正在重新解析');
    await _load();
  }

  Future<void> _playMedia(VideoMedia media) async {
    final result = _result;
    if (result == null || media.url.trim().isEmpty) return;
    final source = buildVideoPlaybackSource(result, media);
    await Navigator.of(context).push<void>(
      MediaPlayerPage.route(
        source: source,
        playerBuilder: widget.playerBuilder,
      ),
    );
  }

  Future<void> _downloadMedia(VideoMedia media) async {
    final result = _result;
    if (result == null) return;
    await _download([buildVideoDownloadRequest(result: result, media: media)]);
  }

  Future<void> _downloadAll() async {
    final result = _result;
    if (result == null || result.medias.isEmpty) return;
    await _download(buildVideoDownloadRequests(result));
  }

  Future<void> _download(List<DownloadRequest> requests) async {
    if (requests.isEmpty || _downloading) return;
    setState(() => _downloading = true);
    try {
      final custom = widget.onDownload;
      if (custom != null) {
        await custom(requests);
      } else {
        final controller = DownloadScope.maybeOf(context);
        if (controller == null) {
          throw const DownloadException('下载服务尚未就绪');
        }
        for (final request in requests) {
          await controller.enqueue(request);
        }
      }
      if (!mounted) return;
      showYunxSnackBar(
        context,
        requests.length == 1 ? '已加入下载队列' : '已加入 ${requests.length} 个下载任务',
      );
    } catch (error) {
      if (mounted) showYunxSnackBar(context, '加入下载失败：$error');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _copyValue(String value, String label) async {
    final text = value.trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showYunxSnackBar(context, '$label已复制');
  }

  Future<void> _copyText([String? text]) async {
    await _copyValue(text ?? _result?.text ?? '', '文案');
  }

  Future<void> _copyLink() async {
    await _copyValue(widget.link.url, '链接');
  }

  Future<void> _addBookmark() async {
    final repo = widget.bookmarks;
    final result = _result;
    if (repo == null || result == null) return;
    final titleController = TextEditingController(text: result.displayTitle);
    final linkController = TextEditingController(
      text: result.url.isEmpty ? widget.link.url : result.url,
    );
    var category = '视频';
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('收藏视频'),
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
                TextField(
                  controller: linkController,
                  minLines: 1,
                  maxLines: 2,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: '作品链接',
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
    if (saved != true || !mounted) return;
    final link = linkController.text.trim();
    if (link.isEmpty) {
      showYunxSnackBar(context, '链接不能为空');
      return;
    }
    await repo.insert(
      link: link,
      title: titleController.text.trim(),
      platform: _platform.displayName,
      category: category,
    );
    if (!mounted) return;
    showYunxSnackBar(context, '已收藏到「$category」');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            _PlatformLogo(platform: _platform, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _platform.displayName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    _loading
                        ? '正在解析'
                        : _error != null
                        ? '解析失败'
                        : _resultSubtitle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (widget.bookmarks != null)
            IconButton(
              tooltip: '添加收藏',
              onPressed: _result == null || _loading ? null : _addBookmark,
              icon: const Icon(Icons.bookmark_add_outlined),
            ),
          if ((_result?.text ?? '').isNotEmpty)
            IconButton(
              tooltip: '复制文案',
              onPressed: _copyText,
              icon: const Icon(Icons.content_copy_outlined),
            ),
          IconButton(
            tooltip: '重新解析',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          if (_webController != null)
            Positioned(
              left: -380,
              top: 0,
              width: 360,
              height: 640,
              child: IgnorePointer(
                child: WebViewWidget(controller: _webController!),
              ),
            ),
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: AppMotion.spatialDefault,
              switchInCurve: AppMotion.spatialCurve,
              switchOutCurve: AppMotion.effectsCurve,
              transitionBuilder: (child, animation) {
                final offset = Tween<Offset>(
                  begin: const Offset(0, 0.025),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: offset, child: child),
                );
              },
              child: _buildBody(),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _result == null || _loading
          ? null
          : _BottomDownloadBar(
              result: _result!,
              busy: _downloading,
              onDownloadAll: _downloadAll,
            ),
    );
  }

  String get _resultSubtitle {
    final result = _result;
    if (result == null) return '';
    final parts = <String>[];
    if (result.videoCount > 0) parts.add('${result.videoCount} 个视频');
    if (result.imageCount > 0) parts.add('${result.imageCount} 张图片');
    if (result.audioCount > 0) parts.add('${result.audioCount} 个音频');
    return parts.isEmpty ? '解析完成' : parts.join(' · ');
  }

  Widget _buildBody() {
    if (_loading) {
      return _LoadingView(key: const ValueKey('loading'), platform: _platform);
    }
    final error = _error;
    if (error != null) {
      return _ErrorView(
        key: const ValueKey('error'),
        platform: _platform,
        error: error,
        onRetry: _load,
        onLogin: _platform.needsLogin ? _login : null,
        onCopyLink: _copyLink,
      );
    }
    final result = _result!;
    return _ResultView(
      key: const ValueKey('result'),
      result: result,
      account: _account,
      onLogin: _login,
      onDownloadMedia: _downloadMedia,
      onPlayMedia: _playMedia,
      busy: _downloading,
      onCopyText: _copyText,
      onCopyValue: _copyValue,
      playerBuilder: widget.playerBuilder,
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({
    super.key,
    required this.result,
    required this.account,
    required this.onLogin,
    required this.onDownloadMedia,
    required this.onPlayMedia,
    required this.busy,
    required this.onCopyText,
    required this.onCopyValue,
    required this.playerBuilder,
  });

  final VideoParseResult result;
  final Account? account;
  final Future<void> Function() onLogin;
  final Future<void> Function(VideoMedia media) onDownloadMedia;
  final Future<void> Function(VideoMedia media) onPlayMedia;
  final bool busy;
  final Future<void> Function([String? text]) onCopyText;
  final Future<void> Function(String value, String label) onCopyValue;
  final MediaPlayerBuilder? playerBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final videos = [
      for (final media in result.medias)
        if (media.kind == VideoMediaKind.video) media,
    ];
    final images = [
      for (final media in result.medias)
        if (media.kind == VideoMediaKind.image) media,
    ];
    final audios = [
      for (final media in result.medias)
        if (media.kind == VideoMediaKind.audio) media,
    ];
    final hasMotion = images.any((media) => media.motionUrl.isNotEmpty);
    final showLoginHint = result.platform.needsLogin && account == null;
    VideoMedia? firstVideo;
    for (final media in videos) {
      if (media.url.trim().isNotEmpty) {
        firstVideo = media;
        break;
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HeroCard(
                  result: result,
                  onCopyAuthor: () {
                    final text = result.authorId.isEmpty
                        ? result.author
                        : '${result.author} @${result.authorId}';
                    onCopyValue(text, '作者信息');
                  },
                ),
                const SizedBox(height: 14),
                _MetaRow(result: result, account: account, onCopy: onCopyValue),
                if (firstVideo != null) ...[
                  const SizedBox(height: 14),
                  _InlineVideo(
                    source: buildVideoPlaybackSource(result, firstVideo),
                    playerBuilder: playerBuilder,
                  ),
                ],
                if (showLoginHint) ...[
                  const SizedBox(height: 14),
                  _HintBanner(
                    icon: Icons.lock_outline,
                    title: '${result.platform.displayName} 未登录',
                    message: _loginHint(result.platform),
                    actionLabel: '去登录',
                    onAction: onLogin,
                  ),
                ],
                if (result.notice.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _HintBanner(
                    icon: Icons.info_outline,
                    title: '解析提示',
                    message: result.notice,
                    tone: _BannerTone.warning,
                  ),
                ],
                if (hasMotion) ...[
                  const SizedBox(height: 14),
                  const _HintBanner(
                    icon: Icons.motion_photos_on_outlined,
                    title: '动图作品',
                    message: '已解析动图资源，当前版本下载静态图片；动态照片合成稍后支持。',
                    tone: _BannerTone.info,
                  ),
                ],
                if (result.text.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _TextCard(
                    text: result.text,
                    onCopy: () => onCopyText(result.text),
                  ),
                ],
                if (videos.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _SectionTitle(
                    icon: Icons.movie_outlined,
                    title: '视频',
                    count: videos.length,
                  ),
                  const SizedBox(height: 10),
                  for (final media in videos) ...[
                    _VideoCard(
                      media: media,
                      busy: busy,
                      onPlay: () => onPlayMedia(media),
                      onDownload: () => onDownloadMedia(media),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
                if (images.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _SectionTitle(
                    icon: Icons.photo_library_outlined,
                    title: '图片',
                    count: images.length,
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 620 ? 3 : 2;
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: images.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 1,
                        ),
                        itemBuilder: (context, index) => _ImageCard(
                          media: images[index],
                          index: index,
                          busy: busy,
                          onDownload: () => onDownloadMedia(images[index]),
                        ),
                      );
                    },
                  ),
                ],
                if (audios.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _SectionTitle(
                    icon: Icons.audiotrack_outlined,
                    title: '音频',
                    count: audios.length,
                  ),
                  const SizedBox(height: 10),
                  for (final media in audios) ...[
                    _VideoCard(
                      media: media,
                      busy: busy,
                      onPlay: () => onPlayMedia(media),
                      onDownload: () => onDownloadMedia(media),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.schedule,
                      size: 13,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '平台直链有时效，请尽快下载',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _SourceLinkChip(url: result.url),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static String _loginHint(VideoPlatform platform) {
    return switch (platform) {
      VideoPlatform.xhs => '小红书网页端对未登录会话直接拦截，登录后才能稳定解析笔记。',
      VideoPlatform.bilibili => '登录后可以获得更完整的视频信息，下载画质也会更高。',
      VideoPlatform.pixiv => '登录后可解析受限作品与更多原图；Pixiv 只支持手动粘贴 Cookie。',
      _ => '登录后可以提升解析成功率。',
    };
  }
}

/// 结果页里第一条视频的播放位：先显示海报，点击后才创建解码器。
class _InlineVideo extends StatefulWidget {
  const _InlineVideo({required this.source, required this.playerBuilder});

  final MediaPlaybackSource source;
  final MediaPlayerBuilder? playerBuilder;

  @override
  State<_InlineVideo> createState() => _InlineVideoState();
}

class _InlineVideoState extends State<_InlineVideo> {
  bool _started = false;

  @override
  void didUpdateWidget(covariant _InlineVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source.url != widget.source.url ||
        oldWidget.source.isHls != widget.source.isHls) {
      _started = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = _started
        ? widget.playerBuilder?.call(widget.source, autoPlay: true) ??
              MediaPlayerView(
                source: widget.source,
                autoPlay: true,
                enableShortcuts: false,
                compact: true,
              )
        : _poster(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: KeyedSubtree(key: const ValueKey('inline-video'), child: player),
      ),
    );
  }

  Widget _poster(BuildContext context) {
    return Material(
      color: Colors.black,
      child: InkWell(
        onTap: () => setState(() => _started = true),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF151A21), Color(0xFF050607)],
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.play_circle_fill_rounded,
                    size: 58,
                    color: Colors.white,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '点击在线播放',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (widget.source.subtitle.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: Text(
                  widget.source.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 把解析结果里的 [VideoMedia] 转成播放器来源。
MediaPlaybackSource buildVideoPlaybackSource(
  VideoParseResult result,
  VideoMedia media,
) {
  final detail = [
    if (media.quality.isNotEmpty) media.quality,
    if (media.isHls) 'HLS',
    if (media.size > 0) formatBytes(media.size),
  ].join(' · ');
  return MediaPlaybackSource(
    url: media.url,
    kind: media.kind == VideoMediaKind.audio
        ? MediaPlaybackKind.audio
        : MediaPlaybackKind.video,
    title: media.fileName.trim().isEmpty ? result.displayTitle : media.fileName,
    subtitle: detail,
    artworkUrl: _secureUrl(result.cover),
    artworkHeaders: media.headers,
    headers: media.headers,
    isHls: media.isHls,
  );
}

class _LoadingView extends StatelessWidget {
  const _LoadingView({super.key, required this.platform});

  final VideoPlatform platform;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = _brandColor(platform);
    final isDouyin = platform == VideoPlatform.douyin;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.65),
          radius: 1.15,
          colors: [brand.withValues(alpha: 0.16), theme.colorScheme.surface],
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.86, end: 1),
                duration: AppMotion.spatialDefault,
                curve: AppMotion.spatialCurve,
                builder: (context, value, child) => Transform.scale(
                  scale: value,
                  child: Opacity(opacity: value.clamp(0, 1), child: child),
                ),
                child: _PlatformLogo(platform: platform, size: 78),
              ),
              const SizedBox(height: 24),
              Text(
                '正在解析${platform.displayName}链接',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                isDouyin ? '正在通过内置网页加载作品，首次可能需要 20–30 秒' : '正在获取作品信息，请稍候',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: 200,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    color: brand,
                    backgroundColor: brand.withValues(alpha: 0.14),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Card(
                  elevation: 0,
                  color: theme.colorScheme.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          platform.needsLogin
                              ? Icons.lock_outline
                              : Icons.bolt_outlined,
                          size: 20,
                          color: brand,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            platform.needsLogin
                                ? '需要登录的内容请先在「账号」页登录${platform.displayName}'
                                : '${platform.displayName} 支持免登录解析',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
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
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    super.key,
    required this.platform,
    required this.error,
    required this.onRetry,
    required this.onLogin,
    required this.onCopyLink,
  });

  final VideoPlatform platform;
  final VideoParseException error;
  final Future<void> Function() onRetry;
  final Future<void> Function()? onLogin;
  final Future<void> Function() onCopyLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brand = _brandColor(platform);
    final icon = switch (error.kind) {
      VideoParseErrorKind.blocked => Icons.shield_outlined,
      VideoParseErrorKind.notFound => Icons.search_off,
      VideoParseErrorKind.network => Icons.cloud_off_outlined,
      VideoParseErrorKind.unsupported => Icons.link_off,
      VideoParseErrorKind.unknown => Icons.error_outline,
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 38, 28, 32),
      children: [
        Center(child: _PlatformLogo(platform: platform, size: 64)),
        const SizedBox(height: 24),
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: scheme.errorContainer.withValues(alpha: 0.65),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 34, color: scheme.onErrorContainer),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          '解析失败',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          error.userMessage,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        if (platform.needsLogin)
          Card(
            elevation: 0,
            color: scheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lock_outline, size: 18, color: brand),
                      const SizedBox(width: 8),
                      Text(
                        '${platform.displayName} 需要登录',
                        style: theme.textTheme.titleSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    platform == VideoPlatform.pixiv
                        ? 'Pixiv 不支持内置网页登录，请从浏览器复制 Cookie 后粘贴。'
                        : '登录后再重新解析，通常可以解决风控或内容不可见问题。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonalIcon(
                      onPressed: onLogin,
                      icon: const Icon(Icons.login, size: 18),
                      label: Text(
                        platform == VideoPlatform.pixiv ? '粘贴 Cookie' : '去登录',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 18),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('重新解析'),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed: onCopyLink,
              icon: const Icon(Icons.link, size: 18),
              label: const Text('复制原链接'),
            ),
            if (onLogin != null && !platform.needsLogin)
              TextButton.icon(
                onPressed: onLogin,
                icon: const Icon(Icons.login, size: 18),
                label: const Text('去登录'),
              ),
          ],
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.result, required this.onCopyAuthor});

  final VideoParseResult result;
  final VoidCallback onCopyAuthor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = _brandColor(result.platform);
    final headers = result.medias.isEmpty
        ? const <String, String>{}
        : result.medias.first.headers;
    final cover = _secureUrl(result.cover);
    final title = result.displayTitle;
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: SizedBox(
        height: 252,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [brand, Color.lerp(brand, Colors.black, 0.42)!],
                ),
              ),
            ),
            if (cover.isNotEmpty)
              Image.network(
                cover,
                fit: BoxFit.cover,
                headers: headers,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return const SizedBox.shrink();
                },
              ),
            Positioned(
              right: -18,
              bottom: -12,
              child: Opacity(
                opacity: 0.18,
                child: _PlatformLogo(platform: result.platform, size: 176),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x22000000),
                    Color(0x33000000),
                    Color(0xE6000000),
                  ],
                  stops: [0, 0.42, 1],
                ),
              ),
            ),
            Positioned(
              left: 18,
              top: 18,
              child: _GlassChip(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PlatformLogo(platform: result.platform, size: 20),
                    const SizedBox(width: 7),
                    Text(
                      result.platform.displayName,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 3,
                      height: 3,
                      decoration: const BoxDecoration(
                        color: Colors.white54,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '解析成功',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (result.author.isNotEmpty)
                    Tooltip(
                      message: '点击复制作者信息',
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onCopyAuthor,
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  result.authorId.isEmpty
                                      ? result.author
                                      : '${result.author}  @${result.authorId}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              const Icon(
                                Icons.content_copy,
                                size: 12,
                                color: Colors.white54,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (result.author.isNotEmpty) const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                    ),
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

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.result, required this.onCopy, this.account});

  final VideoParseResult result;
  final Account? account;
  final Future<void> Function(String value, String label) onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = _formatTimestamp(result.timestampSeconds);
    final items = <Widget>[
      if (result.author.isNotEmpty)
        _MetaItem(
          icon: Icons.person_outline,
          text: result.author,
          tooltip: '点击复制作者',
          onTap: () => onCopy(result.author, '作者'),
        ),
      if (result.authorId.isNotEmpty)
        _MetaItem(
          icon: Icons.alternate_email,
          text: '@${result.authorId}',
          tooltip: '点击复制作者 ID',
          onTap: () => onCopy(result.authorId, '作者 ID'),
        ),
      if (date.isNotEmpty) _MetaItem(icon: Icons.schedule, text: date),
      if (account != null)
        _MetaItem(
          icon: Icons.verified_user_outlined,
          text: '已登录 · ${account!.displayName}',
          tooltip: '点击复制账号',
          onTap: () => onCopy(account!.displayName, '账号'),
        )
      else if (result.platform.needsLogin)
        _MetaItem(icon: Icons.verified_user_outlined, text: '支持登录'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(99),
            ),
            child: item,
          ),
      ],
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({
    required this.icon,
    required this.text,
    this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final String text;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 5),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 230),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (onTap != null) ...[
          const SizedBox(width: 4),
          Icon(
            Icons.content_copy,
            size: 11,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ],
    );
    final content = onTap == null
        ? row
        : MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: row,
            ),
          );
    return tooltip == null
        ? content
        : Tooltip(message: tooltip!, child: content);
  }
}

class _TextCard extends StatefulWidget {
  const _TextCard({required this.text, required this.onCopy});

  final String text;
  final VoidCallback onCopy;

  @override
  State<_TextCard> createState() => _TextCardState();
}

class _TextCardState extends State<_TextCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final canExpand = widget.text.runes.length > 140;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.notes_outlined,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text('作品文案', style: theme.textTheme.titleSmall),
                const Spacer(),
                IconButton(
                  tooltip: '复制文案',
                  onPressed: widget.onCopy,
                  icon: const Icon(Icons.content_copy_outlined, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 2),
            AnimatedSize(
              duration: AppMotion.spatialFast,
              curve: AppMotion.spatialCurve,
              alignment: Alignment.topCenter,
              child: SelectionArea(
                child: Text(
                  widget.text,
                  maxLines: _expanded ? null : 5,
                  overflow: _expanded
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface,
                    height: 1.5,
                  ),
                ),
              ),
            ),
            if (canExpand)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Text(_expanded ? '收起' : '展开全文'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.icon,
    required this.title,
    required this.count,
  });

  final IconData icon;
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 19, color: scheme.primary),
        const SizedBox(width: 8),
        Text(title, style: theme.textTheme.titleMedium),
        const SizedBox(width: 7),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
      ],
    );
  }
}

class _VideoCard extends StatelessWidget {
  const _VideoCard({
    required this.media,
    required this.busy,
    required this.onPlay,
    required this.onDownload,
  });

  final VideoMedia media;
  final bool busy;
  final VoidCallback onPlay;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final detail = [
      if (media.quality.isNotEmpty) media.quality,
      if (media.isHls) 'HLS',
      if (media.size > 0) formatBytes(media.size),
    ].join(' · ');
    final canPlay = media.url.trim().isNotEmpty;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canPlay ? onPlay : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      scheme.primaryContainer,
                      scheme.secondaryContainer,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  media.kind == VideoMediaKind.audio
                      ? Icons.audiotrack_outlined
                      : Icons.play_arrow_rounded,
                  color: scheme.onPrimaryContainer,
                  size: 30,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      media.kind == VideoMediaKind.audio ? '音频' : '视频',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      media.fileName.isEmpty ? '未命名' : media.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        detail,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: '下载',
                onPressed: busy ? null : onDownload,
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImageCard extends StatelessWidget {
  const _ImageCard({
    required this.media,
    required this.index,
    required this.busy,
    required this.onDownload,
  });

  final VideoMedia media;
  final int index;
  final bool busy;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final url = _secureUrl(media.url);
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (url.isNotEmpty)
            Image.network(
              url,
              fit: BoxFit.cover,
              headers: media.headers,
              cacheWidth: 700,
              errorBuilder: (_, _, _) =>
                  _ImagePlaceholder(icon: Icons.broken_image_outlined),
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return _ImagePlaceholder(
                  icon: Icons.image_outlined,
                  progress: progress.expectedTotalBytes == null
                      ? null
                      : progress.cumulativeBytesLoaded /
                            progress.expectedTotalBytes!,
                );
              },
            )
          else
            const _ImagePlaceholder(icon: Icons.image_outlined),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x00000000),
                  Color(0x11000000),
                  Color(0x99000000),
                ],
                stops: [0, 0.55, 1],
              ),
            ),
          ),
          Positioned(
            left: 9,
            top: 9,
            child: _Badge(
              text: '#${index + 1}',
              background: Colors.black.withValues(alpha: 0.42),
              foreground: Colors.white,
            ),
          ),
          if (media.quality.isNotEmpty)
            Positioned(
              right: 9,
              top: 9,
              child: _Badge(
                text: media.quality,
                background: Colors.white.withValues(alpha: 0.9),
                foreground: Colors.black87,
              ),
            ),
          Positioned(
            left: 10,
            right: 48,
            bottom: 9,
            child: Text(
              media.fileName.isEmpty ? '图片' : media.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Positioned(
            right: 7,
            bottom: 7,
            child: IconButton.filled(
              tooltip: '下载这张图片',
              onPressed: busy ? null : onDownload,
              style: IconButton.styleFrom(
                minimumSize: const Size(40, 40),
                maximumSize: const Size(40, 40),
                backgroundColor: Colors.white.withValues(alpha: 0.92),
                foregroundColor: Colors.black87,
              ),
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder({required this.icon, this.progress});

  final IconData icon;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.surfaceContainerHigh, scheme.surfaceContainer],
        ),
      ),
      child: Center(
        child: progress == null
            ? Icon(icon, color: scheme.onSurfaceVariant, size: 28)
            : SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 2,
                ),
              ),
      ),
    );
  }
}

class _BottomDownloadBar extends StatelessWidget {
  const _BottomDownloadBar({
    required this.result,
    required this.busy,
    required this.onDownloadAll,
  });

  final VideoParseResult result;
  final bool busy;
  final Future<void> Function() onDownloadAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final count = result.medias.length;
    final label = switch ((result.videoCount, result.imageCount, count)) {
      (1, 0, 1) => '下载视频',
      (0, 1, 1) => '下载图片',
      (0, _, _) => '下载全部 $count 张图片',
      _ => '下载全部 $count 项',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: busy || count == 0 ? null : onDownloadAll,
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_rounded),
                  label: Text(label),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HintBanner extends StatelessWidget {
  const _HintBanner({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.tone = _BannerTone.info,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final Future<void> Function()? onAction;
  final _BannerTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (background, foreground) = switch (tone) {
      _BannerTone.warning => (
        scheme.tertiaryContainer.withValues(alpha: 0.6),
        scheme.onTertiaryContainer,
      ),
      _BannerTone.info => (scheme.surfaceContainerLow, scheme.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: foreground,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

enum _BannerTone { info, warning }

class _GlassChip extends StatelessWidget {
  const _GlassChip({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: child,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.background,
    required this.foreground,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: foreground, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _SourceLinkChip extends StatelessWidget {
  const _SourceLinkChip({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Center(
      child: Tooltip(
        message: url,
        child: Text(
          _hostOf(url),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
    );
  }
}

class _PlatformLogo extends StatelessWidget {
  const _PlatformLogo({required this.platform, required this.size});

  final VideoPlatform platform;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = platformLogo(platform.id);
    if (asset == null) {
      return Icon(
        Icons.smart_display_outlined,
        size: size,
        color: _brandColor(platform),
      );
    }
    return Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, _, _) => Icon(
        Icons.smart_display_outlined,
        size: size,
        color: _brandColor(platform),
      ),
    );
  }
}

Color _brandColor(VideoPlatform platform) {
  return switch (platform) {
    VideoPlatform.douyin => const Color(0xFF161823),
    VideoPlatform.kuaishou => const Color(0xFFFF5000),
    VideoPlatform.weibo => const Color(0xFFE6162D),
    VideoPlatform.acfun => const Color(0xFFFD4C5D),
    VideoPlatform.bilibili => const Color(0xFFFB7299),
    VideoPlatform.xhs => const Color(0xFFFF2442),
    VideoPlatform.pixiv => const Color(0xFF0096FA),
  };
}

String _secureUrl(String url) {
  if (url.startsWith('//')) return 'https:$url';
  if (url.startsWith('http://')) return 'https://${url.substring(7)}';
  return url;
}

String _formatTimestamp(int seconds) {
  if (seconds <= 0) return '';
  final time = DateTime.fromMillisecondsSinceEpoch(seconds * 1000).toLocal();
  final now = DateTime.now();
  String two(int value) => value.toString().padLeft(2, '0');
  if (time.year == now.year) {
    return '${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}';
  }
  return '${time.year}-${two(time.month)}-${two(time.day)}';
}

String _hostOf(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return url;
  return uri.host;
}
