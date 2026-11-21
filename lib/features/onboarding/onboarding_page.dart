/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../../data/system/open_url.dart';
import '../../data/system/permissions_client.dart';

const String _githubRepo = 'https://github.com/CYQawa/YunX';
const String _qqGroup = '635207650';
const String _qqGroupUrl =
    'mqqapi://card/show_pslcard?src_type=internal&version=1&uin=635207650&card_type=group&source=qrcode';

/// 首次启动的三页欢迎页：欢迎 / 协议 / 权限。
///
/// 参照 Kotlin 版的 `OnboardingScreen`：背景三个缓慢漂移的光斑、底部居中进度点、
/// 左侧上一步、右侧下一步/开始使用。最后一页在 Android 9 及以下未授权存储时禁止完成。
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    required this.onFinish,
    this.permissions = const PermissionsClient(),
  });

  final Future<void> Function() onFinish;
  final PermissionsClient permissions;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with WidgetsBindingObserver {
  static const int _pageCount = 3;

  final PageController _controller = PageController();
  int _page = 0;
  bool _finishing = false;
  bool _storageDenied = false;
  PermissionSnapshot? _snapshot;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshPermissions());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refreshPermissions());
  }

  Future<void> _refreshPermissions() async {
    final snapshot = await widget.permissions.status();
    if (!mounted) return;
    setState(() {
      _snapshot = snapshot;
      if (snapshot.storageGranted) _storageDenied = false;
    });
  }

  Future<void> _finish() async {
    if (_finishing) return;
    final snapshot = _snapshot;
    if (snapshot == null || snapshot.storageBlocking) return;
    setState(() => _finishing = true);
    await widget.onFinish();
    if (mounted) setState(() => _finishing = false);
  }

  void _next() {
    if (_page >= _pageCount - 1) {
      unawaited(_finish());
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  void _previous() {
    if (_page <= 0) return;
    _controller.previousPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _requestStorage() async {
    if (_storageDenied) {
      await widget.permissions.openAppDetails();
      return;
    }
    setState(() => _storageDenied = true);
    await widget.permissions.requestStorage();
    await _refreshPermissions();
  }

  Future<void> _requestNotifications() async {
    final snapshot = _snapshot;
    if (snapshot?.canRequestNotifications == true) {
      await widget.permissions.requestNotifications();
      await _refreshPermissions();
    } else {
      await widget.permissions.openNotificationSettings();
    }
  }

  Future<void> _requestBattery() async {
    await widget.permissions.requestBatteryOptimization();
  }

  void _openGithub() {
    unawaited(openExternalUrl(_githubRepo));
  }

  Future<void> _openQq() async {
    final opened = await openExternalUrl(_qqGroupUrl);
    if (opened) return;
    await Clipboard.setData(const ClipboardData(text: _qqGroup));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('未安装 QQ，群号已复制：$_qqGroup')));
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final finishEnabled = snapshot != null && !snapshot.storageBlocking;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const BlobBackground(),
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: PageView(
                    controller: _controller,
                    onPageChanged: (value) => setState(() => _page = value),
                    children: [
                      _WelcomePage(
                        onGithub: _openGithub,
                        onQq: () => unawaited(_openQq()),
                      ),
                      const _TermsPage(),
                      _PermissionsPage(
                        snapshot: snapshot,
                        storageDenied: _storageDenied,
                        onRequestNotifications: () =>
                            unawaited(_requestNotifications()),
                        onRequestBattery: () => unawaited(_requestBattery()),
                        onRequestStorage: () => unawaited(_requestStorage()),
                      ),
                    ],
                  ),
                ),
                _OnboardingBottomBar(
                  page: _page,
                  pageCount: _pageCount,
                  finishEnabled: finishEnabled && !_finishing,
                  onPrevious: _previous,
                  onNext: _next,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 底色 + 三个径向渐变光斑，17s/22.3s/27.6s 线性往返漂移。
class BlobBackground extends StatefulWidget {
  const BlobBackground({super.key});

  @override
  State<BlobBackground> createState() => _BlobBackgroundState();
}

class _BlobBackgroundState extends State<BlobBackground>
    with TickerProviderStateMixin {
  late final List<AnimationController> _controllers = [
    AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 17000),
    )..repeat(reverse: true),
    AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 22300),
    )..repeat(reverse: true),
    AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 27600),
    )..repeat(reverse: true),
  ];

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _BlobPainter(
          surface: scheme.surface,
          blobs: [
            (scheme.primary, 0.34, 0.0),
            (scheme.tertiary, 0.28, 0.34),
            (scheme.secondary, 0.24, 0.67),
          ],
          values: _controllers,
        ),
      ),
    );
  }
}

typedef _BlobSpec = (Color, double, double);

class _BlobPainter extends CustomPainter {
  _BlobPainter({
    required this.surface,
    required this.blobs,
    required this.values,
  }) : super(repaint: Listenable.merge(values));

  final Color surface;
  final List<_BlobSpec> blobs;
  final List<AnimationController> values;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = surface);
    final shortest = math.min(size.width, size.height);
    for (var i = 0; i < blobs.length; i++) {
      final (color, alpha, phase) = blobs[i];
      final t = (values[i].value + phase) % 1.0;
      final angle = 2 * math.pi * t;
      final center = Offset(
        size.width * (0.5 + 0.40 * math.cos(angle)),
        size.height * (0.5 + 0.32 * math.sin(angle * 0.85 + phase * 6)),
      );
      final radius = shortest * (0.62 + 0.10 * math.sin(angle * 1.3));
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BlobPainter oldDelegate) => false;
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({required this.onGithub, required this.onQq});

  final VoidCallback onGithub;
  final VoidCallback onQq;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    gradient: LinearGradient(
                      colors: [scheme.primary, scheme.tertiary],
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(30),
                    child: Image.asset(
                      'assets/icon/app_icon.png',
                      width: 112,
                      height: 112,
                      fit: BoxFit.cover,
                      semanticLabel: '云析图标',
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                Text(
                  AppInfo.name,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${AppInfo.nameEn} · v${AppInfo.version}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '网盘与视频链接解析 · 在线预览 · 高速下载',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 26),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: const [
                    _FactChip('10 大网盘'),
                    _FactChip('7 大视频平台'),
                    _FactChip('分片下载'),
                    _FactChip('完全免费'),
                  ],
                ),
                const SizedBox(height: 30),
                Card(
                  margin: EdgeInsets.zero,
                  color: scheme.surfaceContainerLow,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onGithub,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: scheme.primaryContainer,
                            child: Icon(
                              Icons.code,
                              size: 20,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '开源仓库',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  'github.com/CYQawa/YunX',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.open_in_new,
                            size: 18,
                            color: scheme.outline,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  color: scheme.primaryContainer,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onQq,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.groups_outlined,
                            size: 16,
                            color: scheme.onPrimaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'QQ 群 $_qqGroup',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.open_in_new,
                            size: 14,
                            color: scheme.onPrimaryContainer,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FactChip extends StatelessWidget {
  const _FactChip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _TermsPage extends StatelessWidget {
  const _TermsPage();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '使用前请阅读',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '云析是开源工具，以下是使用条款与免责说明',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          _TermsCard(
            icon: Icons.description_outlined,
            title: '用户协议',
            paragraphs: const [
              '本应用是开源的网盘分享链接解析与下载工具，仅供个人学习、技术交流使用，请勿用于任何商业用途。',
              '请遵守你所使用网盘的服务条款及当地法律法规；不得利用本应用下载、传播侵权或违法内容。',
              '网盘账号凭证（Cookie / Token）仅保存在本机，不会上传到任何服务器。',
              '应用按「现状」提供，不保证解析成功率与下载速度，也不对你的使用结果作出任何承诺。',
            ],
          ),
          const SizedBox(height: 12),
          _TermsCard(
            icon: Icons.shield_outlined,
            title: '免责声明',
            paragraphs: const [
              '下载内容的版权归原作者所有，请于下载后 24 小时内删除。',
              '使用本应用产生的任何后果由使用者自行承担，开发者不承担由此引起的任何责任。',
            ],
          ),
          const SizedBox(height: 12),
          _TermsCard(
            icon: Icons.code,
            title: '开源协议',
            paragraphs: const [
              '本项目基于 GNU AGPL-3.0 协议开源，源码公开于 github.com/CYQawa/YunX。',
            ],
          ),
          const SizedBox(height: 18),
          Text(
            '点击下方「开始使用」即表示你已阅读并同意以上条款',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _TermsCard extends StatelessWidget {
  const _TermsCard({
    required this.icon,
    required this.title,
    required this.paragraphs,
  });

  final IconData icon;
  final String title;
  final List<String> paragraphs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < paragraphs.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              Text(
                paragraphs[i],
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.55,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PermissionsPage extends StatelessWidget {
  const _PermissionsPage({
    required this.snapshot,
    required this.storageDenied,
    required this.onRequestNotifications,
    required this.onRequestBattery,
    required this.onRequestStorage,
  });

  final PermissionSnapshot? snapshot;
  final bool storageDenied;
  final VoidCallback onRequestNotifications;
  final VoidCallback onRequestBattery;
  final VoidCallback onRequestStorage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final state = snapshot ?? const PermissionSnapshot.fallback();
    final storageRequired = state.storageRequired;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Text(
            '权限准备',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            storageRequired
                ? '云析只用下面这几项系统授权。存储权限是 Android 9 及以下保存文件的必要权限，必须授权；其余两项可以跳过，之后也能在「设置」里随时更改'
                : '云析只用下面这几项系统授权，都可以跳过，之后也能在「设置」里随时更改',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          _PermissionCard(
            icon: Icons.notifications_outlined,
            title: '通知权限',
            description: '下载进度、完成提醒显示在通知栏，也能让前台服务更稳地活下去；关闭后下载照常进行，只是看不到进度。',
            granted: state.notificationsEnabled,
            grantedText: '已开启',
            actionText: state.canRequestNotifications ? '授权' : '去设置',
            onAction: onRequestNotifications,
          ),
          const SizedBox(height: 12),
          _PermissionCard(
            icon: Icons.battery_charging_full_outlined,
            title: '后台运行',
            description: '把云析加入「忽略电池优化」白名单，锁屏或切到后台后下载不会被系统冻结（推荐开启）。',
            granted: state.batteryIgnored,
            grantedText: '已加入白名单',
            actionText: '去设置',
            onAction: onRequestBattery,
          ),
          const SizedBox(height: 12),
          _PermissionCard(
            icon: Icons.storage_outlined,
            title: '存储权限',
            description: storageRequired
                ? '保存文件到系统「下载」目录需要存储权限；Android 9 及以下这是必要权限，必须授权才能保存文件。'
                : 'Android 10 及以上保存文件走系统媒体库，不需要存储权限。',
            granted: !storageRequired || state.storageGranted,
            grantedText: storageRequired ? '已授权' : '无需授权',
            actionText: storageRequired && !state.storageGranted
                ? (storageDenied ? '去设置授权' : '授权')
                : null,
            onAction: onRequestStorage,
          ),
          const SizedBox(height: 18),
          Text(
            storageRequired
                ? '跳过的影响：没有通知权限 → 通知栏看不到下载进度；没有后台运行白名单 → 息屏后下载可能被暂停。存储权限是必要权限，未授权无法保存文件，所以必须授权后才能开始使用。'
                : '跳过的影响：没有通知权限 → 通知栏看不到下载进度；没有后台运行白名单 → 息屏后下载可能被暂停。Android 10 及以上保存文件不需要存储权限。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.granted,
    required this.grantedText,
    required this.actionText,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool granted;
  final String grantedText;
  final String? actionText;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (granted) ...[
                  const Spacer(),
                  Icon(
                    Icons.check_circle_outline,
                    size: 15,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    grantedText,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(
              description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.55,
              ),
            ),
            if (!granted && actionText != null) ...[
              const SizedBox(height: 10),
              FilledButton.tonal(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(actionText!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OnboardingBottomBar extends StatelessWidget {
  const _OnboardingBottomBar({
    required this.page,
    required this.pageCount,
    required this.finishEnabled,
    required this.onPrevious,
    required this.onNext,
  });

  final int page;
  final int pageCount;
  final bool finishEnabled;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final last = page == pageCount - 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < pageCount; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: i == page ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == page
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: AnimatedOpacity(
              opacity: page > 0 ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: IgnorePointer(
                ignoring: page == 0,
                child: TextButton.icon(
                  onPressed: onPrevious,
                  icon: const Icon(Icons.chevron_left, size: 18),
                  label: const Text('上一步'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(0, 40),
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: last && !finishEnabled ? null : onNext,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                minimumSize: const Size(0, 44),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Row(
                  key: ValueKey(last),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (last) ...[
                      const Icon(Icons.check, size: 18),
                      const SizedBox(width: 6),
                    ],
                    Text(last ? '开始使用' : '下一步'),
                    if (!last) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
