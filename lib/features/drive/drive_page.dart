/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/navigation/app_top_bar.dart';
import '../../app/navigation/main_tab.dart';
import '../../app/theme/app_shapes.dart';
import '../../core/platform.dart';
import '../../data/auth/account_repository.dart';
import '../../data/cloud/drive_provider.dart';
import '../../data/cloud/drive_providers.dart';
import '../../data/network/quark_models.dart';
import '../../data/network/share_platform.dart';
import '../../data/settings/app_settings.dart';
import '../../ui/format.dart';
import '../../ui/platform_logo.dart';
import '../../ui/snackbar.dart';
import '../../ui/section_label.dart';
import '../login/api_login_page.dart';
import '../login/ilanzou_login_page.dart';
import '../login/lanzou_login_page.dart';
import '../login/login_registry.dart';
import '../login/login_spec.dart';
import '../login/manual_cookie_page.dart';
import '../login/pan123_login_page.dart';
import '../login/web_login_page.dart';
import '../login/xunlei_api_login_page.dart';
import 'account_sheet.dart';
import 'cloud_drive_page.dart';

class DrivePage extends StatefulWidget {
  const DrivePage({
    super.key,
    required this.repository,
    this.refreshListenable,
  });

  final AccountRepository repository;

  /// 认证导入等外部操作完成后，用它通知网盘页重新读取账号。
  final ValueListenable<int>? refreshListenable;

  @override
  State<DrivePage> createState() => _DrivePageState();
}

class _DrivePageState extends State<DrivePage> {
  static const double _gap = 12;

  AccountRepository get _repo => widget.repository;

  late Future<List<Account>> _accountsFuture = _repo.all();

  final Map<String, QuotaInfo?> _quotaCache = {};
  final Set<String> _quotaLoading = {};
  String? _quotaAccountsSignature;
  int _quotaGeneration = 0;

  @override
  void initState() {
    super.initState();
    widget.refreshListenable?.addListener(_reload);
  }

  @override
  void dispose() {
    widget.refreshListenable?.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _accountsFuture = _repo.all();
      _quotaGeneration++;
      _quotaCache.clear();
      _quotaLoading.clear();
      _quotaAccountsSignature = null;
    });
  }

  static String _accountsSignature(List<Account> accounts) => accounts
      .map((a) => '${a.id}:${a.updatedAt.millisecondsSinceEpoch}')
      .join('|');

  static String? _quotaKey(LoginSpec spec, List<Account> accounts) {
    final list = accounts
        .where((a) => a.platform == spec.platformId)
        .toList(growable: false);
    if (list.isEmpty) return null;
    final primary = list.firstWhere(
      (a) => a.isPrimary,
      orElse: () => list.first,
    );
    return '${spec.platformId}|${primary.id}|'
        '${primary.updatedAt.millisecondsSinceEpoch}';
  }

  List<LoginSpec> _visibleSpecs(
    List<LoginSpec> specs,
    List<Account> accounts,
    AppSettings? settings,
  ) {
    final ordered = _orderSpecs(specs, settings);
    final hide = settings?.hideUnloggedDrives ?? false;
    if (!hide) return ordered;
    return ordered
        .where((spec) => _hasAccount(accounts, spec))
        .toList(growable: false);
  }

  String _quotaSignature(List<Account> accounts, AppSettings? settings) {
    final visible = [
      ..._visibleSpecs(
        loginSpecs,
        accounts,
        settings,
      ).map((spec) => 'd:${spec.platformId}'),
      ..._visibleSpecs(
        videoLoginSpecs,
        accounts,
        settings,
      ).map((spec) => 'v:${spec.platformId}'),
    ];
    return '${_accountsSignature(accounts)}#${visible.join(',')}';
  }

  void _scheduleQuotaLoad(List<Account> accounts, AppSettings? settings) {
    final signature = _quotaSignature(accounts, settings);
    if (signature == _quotaAccountsSignature) return;
    _quotaAccountsSignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadQuotas(accounts, settings));
    });
  }

  Future<void> _loadQuotas(
    List<Account> accounts,
    AppSettings? settings, {
    bool force = false,
  }) async {
    final specs = [
      ..._visibleSpecs(loginSpecs, accounts, settings),
      ..._visibleSpecs(videoLoginSpecs, accounts, settings),
    ];
    final generation = _quotaGeneration;
    final futures = <Future<void>>[];
    for (final spec in specs) {
      final key = _quotaKey(spec, accounts);
      if (key == null) continue;
      if (!force && _quotaCache.containsKey(key)) continue;
      if (!_quotaLoading.add(key)) continue;
      futures.add(_fetchQuota(spec, accounts, key, generation));
    }
    if (futures.isEmpty) return;
    if (mounted) setState(() {});
    await Future.wait(futures);
  }

  Future<void> _fetchQuota(
    LoginSpec spec,
    List<Account> accounts,
    String key,
    int generation,
  ) async {
    QuotaInfo? quota;
    DriveProvider? provider;
    try {
      final platform = SharePlatform.values
          .where((p) => p.name == spec.platformId)
          .firstOrNull;
      final list = accounts
          .where((a) => a.platform == spec.platformId)
          .toList(growable: false);
      if (platform == null || list.isEmpty) return;
      final account = list.firstWhere(
        (a) => a.isPrimary,
        orElse: () => list.first,
      );
      provider = createDriveProvider(platform, repository: _repo);
      if (provider == null) return;
      quota = await provider.getQuota(account: account);
    } catch (_) {
      quota = null;
    } finally {
      provider?.dispose();
      if (mounted && generation == _quotaGeneration) {
        setState(() {
          _quotaCache[key] = quota;
          _quotaLoading.remove(key);
        });
      }
    }
  }

  Future<void> _refresh() async {
    final accounts = await _repo.all();
    if (!mounted) return;
    _quotaGeneration++;
    _quotaCache.clear();
    _quotaLoading.clear();
    _quotaAccountsSignature = _quotaSignature(
      accounts,
      AppSettingsScope.maybeOf(context),
    );
    setState(() => _accountsFuture = Future.value(accounts));
    await _loadQuotas(accounts, AppSettingsScope.maybeOf(context), force: true);
  }

  Future<void> _login(LoginSpec spec, {bool newAccount = false}) async {
    final page = switch (spec.kind) {
      LoginKind.pan123 => Pan123LoginPage(spec: spec),
      LoginKind.guangya => ApiLoginPage(
        platformId: spec.platformId,
        displayName: spec.displayName,
      ),
      LoginKind.ilanzou => ILanzouLoginPage(repository: _repo),
      LoginKind.lanzou => const LanzouLoginPage(),
      LoginKind.xunlei => XunleiApiLoginPage(repository: _repo),
      LoginKind.web =>
        spec.copy.manualOnly || !AppPlatform.supportsWebView
            ? ManualCookiePage(spec: spec)
            : WebLoginPage(spec: spec),
    };
    final result = await Navigator.of(context)
        .push<LoginResult>(MaterialPageRoute(builder: (_) => page));
    if (result == null) return;
    final existing = await _repo.byPlatform(spec.platformId);
    // 与原版一致：已有账号时新登录覆盖主账号那一行，只有点「添加账号」才落成新行
    final id = newAccount || existing.isEmpty
        ? '${spec.platformId}:${DateTime.now().millisecondsSinceEpoch}'
        : existing
              .firstWhere((a) => a.isPrimary, orElse: () => existing.first)
              .id;
    await _repo.upsert(
      id: id,
      platform: spec.platformId,
      nickname: result.nickname,
      kind: spec.credentialKind,
      credential: result.credential,
    );
    _reload();
  }

  Future<void> _openCloud(LoginSpec spec, List<Account> accounts) async {
    final platform = SharePlatform.values
        .where((p) => p.name == spec.platformId)
        .firstOrNull;
    if (platform == null) {
      showYunxSnackBar(context, '${spec.displayName} 暂未接入');
      return;
    }
    final provider = createDriveProvider(platform, repository: _repo);
    if (provider == null) {
      showYunxSnackBar(context, '${spec.displayName} 暂未接入');
      return;
    }
    final account = accounts.firstWhere(
      (a) => a.isPrimary,
      orElse: () => accounts.first,
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CloudDrivePage(
          provider: provider,
          account: account,
          platform: platform,
        ),
      ),
    );
    provider.dispose();
  }

  Future<void> _openAccounts(LoginSpec spec) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AccountSheet(
        spec: spec,
        repository: _repo,
        onAddAccount: () => _login(spec, newAccount: true),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return FutureBuilder<List<Account>>(
      future: _accountsFuture,
      builder: (context, snapshot) {
        final accounts = snapshot.data ?? const <Account>[];
        final settings = AppSettingsScope.maybeOf(context);
        final visibleDrives = _visibleSpecs(loginSpecs, accounts, settings);
        final visibleVideos = _visibleSpecs(
          videoLoginSpecs,
          accounts,
          settings,
        );
        _scheduleQuotaLoad(accounts, settings);
        return RefreshIndicator(
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              buildTopBar(tab: MainTab.drive),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel('网盘账号'),
                      Text(
                        '登录后即可自动携带凭证解析与下载　长按卡片可拖动排序',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverReorderableList(
                  itemCount: visibleDrives.length,
                  onReorderItem: (oldIndex, newIndex) {
                    final reordered = [...visibleDrives];
                    reordered.insert(newIndex, reordered.removeAt(oldIndex));
                    _saveOrder(reordered, visibleVideos, settings);
                  },
                  itemBuilder: (context, index) {
                    final spec = visibleDrives[index];
                    return Padding(
                      key: ValueKey(spec.platformId),
                      padding: const EdgeInsets.only(bottom: _gap),
                      child: ReorderableDelayedDragStartListener(
                        index: index,
                        child: _PlatformCard(
                          spec: spec,
                          accounts: accounts
                              .where((a) => a.platform == spec.platformId)
                              .toList(),
                          quota: _quotaCache[_quotaKey(spec, accounts)],
                          quotaLoading: _quotaLoading.contains(
                            _quotaKey(spec, accounts),
                          ),
                          onLogin: () => _login(spec),
                          onOpen: (items) => _openCloud(spec, items),
                          onManage: () => _openAccounts(spec),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (visibleVideos.isNotEmpty) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('视频解析'),
                        Text(
                          '登录后可提升视频解析成功率与可用内容',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverReorderableList(
                    itemCount: visibleVideos.length,
                    onReorderItem: (oldIndex, newIndex) {
                      final reordered = [...visibleVideos];
                      reordered.insert(newIndex, reordered.removeAt(oldIndex));
                      _saveOrder(visibleDrives, reordered, settings);
                    },
                    itemBuilder: (context, index) {
                      final spec = visibleVideos[index];
                      return Padding(
                        key: ValueKey(spec.platformId),
                        padding: const EdgeInsets.only(bottom: _gap),
                        child: ReorderableDelayedDragStartListener(
                          index: index,
                          child: _PlatformCard(
                            spec: spec,
                            accounts: accounts
                                .where((a) => a.platform == spec.platformId)
                                .toList(),
                            quota: _quotaCache[_quotaKey(spec, accounts)],
                            quotaLoading: _quotaLoading.contains(
                              _quotaKey(spec, accounts),
                            ),
                            onLogin: () => _login(spec),
                            onOpen: (items) => _openCloud(spec, items),
                            onManage: () => _openAccounts(spec),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (visibleDrives.isEmpty && visibleVideos.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(24, 48, 24, 48),
                    child: Center(child: Text('未登录的网盘已隐藏')),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        );
      },
    );
  }

  static bool _hasAccount(List<Account> accounts, LoginSpec spec) =>
      accounts.any((a) => a.platform == spec.platformId);

  static List<LoginSpec> _orderSpecs(
    List<LoginSpec> specs,
    AppSettings? settings,
  ) {
    final order = settings?.driveOrder ?? const <String>[];
    if (order.isEmpty) return specs;
    final index = <String, int>{
      for (var i = 0; i < order.length; i++) order[i]: i,
    };
    final sorted = [...specs];
    sorted.sort((a, b) {
      final ai = index[a.platformId] ?? (1000 + specs.indexOf(a));
      final bi = index[b.platformId] ?? (1000 + specs.indexOf(b));
      return ai.compareTo(bi);
    });
    return sorted;
  }

  void _saveOrder(
    List<LoginSpec> drives,
    List<LoginSpec> videos,
    AppSettings? settings,
  ) {
    // 隐藏的平台仍保留原相对位置，放到可见平台之后。
    final hiddenDrives = loginSpecs
        .where((s) => !drives.any((d) => d.platformId == s.platformId))
        .map((e) => e.platformId);
    final hiddenVideos = videoLoginSpecs
        .where((s) => !videos.any((d) => d.platformId == s.platformId))
        .map((e) => e.platformId);
    settings?.setDriveOrder([
      ...drives.map((e) => e.platformId),
      ...hiddenDrives,
      ...videos.map((e) => e.platformId),
      ...hiddenVideos,
    ]);
  }
}

/// 平台卡：显示登录态、空间配额，点按登录或管理账号。
class _PlatformCard extends StatelessWidget {
  const _PlatformCard({
    required this.spec,
    required this.accounts,
    required this.quota,
    required this.quotaLoading,
    required this.onLogin,
    required this.onOpen,
    required this.onManage,
  });

  final LoginSpec spec;
  final List<Account> accounts;
  final QuotaInfo? quota;
  final bool quotaLoading;
  final VoidCallback onLogin;
  final ValueChanged<List<Account>> onOpen;
  final VoidCallback onManage;

  static String _logoId(String platformId) {
    final index = platformId.indexOf(':');
    return index < 0 ? platformId : platformId.substring(index + 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final loggedIn = accounts.isNotEmpty;
    final quota = this.quota;
    final logo = platformLogo(_logoId(spec.platformId));
    final primary = loggedIn ? accounts.first : null;
    final status = !loggedIn
        ? '未登录'
        : accounts.length == 1
        ? primary!.displayName
        : '${primary!.displayName} 等 ${accounts.length} 个账号';
    final ratio = quota != null && quota.total > 0
        ? (quota.used / quota.total).clamp(0.0, 1.0)
        : 0.0;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: AppShapes.of(context).large),
      child: InkWell(
        borderRadius: AppShapes.of(context).large,
        onTap: loggedIn ? () => onOpen(accounts) : onLogin,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Opacity(
                    opacity: loggedIn ? 1 : 0.45,
                    child: logo == null
                        ? Icon(
                            Icons.folder_outlined,
                            size: 40,
                            color: scheme.primary,
                          )
                        : Image.asset(
                            logo,
                            width: 40,
                            height: 40,
                            fit: BoxFit.contain,
                          ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spec.displayName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: loggedIn ? onManage : onLogin,
                    child: Text(loggedIn ? '管理' : '登录'),
                  ),
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: quota == null
                    ? (quotaLoading
                          ? const Padding(
                              padding: EdgeInsets.only(top: 10),
                              child: LinearProgressIndicator(minHeight: 2),
                            )
                          : const SizedBox.shrink())
                    : Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '已用 ${formatBytes(quota.used)} / '
                                    '${formatBytes(quota.total)}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${(ratio * 100).toStringAsFixed(1)}%',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 5,
                                backgroundColor: scheme.surfaceContainerHighest,
                              ),
                            ),
                          ],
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
