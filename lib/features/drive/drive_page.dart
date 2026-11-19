/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../app/navigation/app_top_bar.dart';
import '../../app/navigation/main_tab.dart';
import '../../app/theme/app_shapes.dart';
import '../../data/auth/account_repository.dart';
import '../../data/cloud/drive_providers.dart';
import '../../data/network/share_platform.dart';
import '../../ui/platform_logo.dart';
import '../../ui/snackbar.dart';
import '../../ui/section_label.dart';
import '../login/api_login_page.dart';
import '../login/ilanzou_login_page.dart';
import '../login/lanzou_login_page.dart';
import '../login/login_registry.dart';
import '../login/login_spec.dart';
import '../login/manual_cookie_page.dart';
import '../login/web_login_page.dart';
import '../login/xunlei_api_login_page.dart';
import 'account_sheet.dart';
import 'cloud_drive_page.dart';

class DrivePage extends StatefulWidget {
  const DrivePage({super.key, required this.repository});

  final AccountRepository repository;

  @override
  State<DrivePage> createState() => _DrivePageState();
}

class _DrivePageState extends State<DrivePage> {
  static const double _gap = 12;

  AccountRepository get _repo => widget.repository;

  late Future<List<Account>> _accountsFuture = _repo.all();

  void _reload() {
    setState(() => _accountsFuture = _repo.all());
  }

  Future<void> _login(LoginSpec spec, {bool newAccount = false}) async {
    final page = switch (spec.kind) {
      LoginKind.guangya => ApiLoginPage(
          platformId: spec.platformId,
          displayName: spec.displayName,
        ),
      LoginKind.ilanzou => ILanzouLoginPage(repository: _repo),
      LoginKind.lanzou => const LanzouLoginPage(),
      LoginKind.xunlei => XunleiApiLoginPage(repository: _repo),
      LoginKind.web => spec.copy.manualOnly
          ? ManualCookiePage(spec: spec)
          : WebLoginPage(spec: spec),
    };
    final result = await Navigator.of(context).push<LoginResult>(
      MaterialPageRoute(builder: (_) => page),
    );
    if (result == null) return;
    final existing = await _repo.byPlatform(spec.platformId);
    // 与原版一致：已有账号时新登录覆盖主账号那一行，只有点「添加账号」才落成新行
    final id = newAccount || existing.isEmpty
        ? '${spec.platformId}:${DateTime.now().millisecondsSinceEpoch}'
        : existing.firstWhere((a) => a.isPrimary, orElse: () => existing.first).id;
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
        final drives = loginSpecs;
        final videos = videoLoginSpecs;

        final items = <Widget>[
          const SectionLabel('网盘账号'),
          Text(
            '登录后即可自动携带凭证解析与下载',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final spec in drives)
            _PlatformCard(
              spec: spec,
              accounts: accounts.where((a) => a.platform == spec.platformId).toList(),
              onLogin: () => _login(spec),
              onOpen: (items) => _openCloud(spec, items),
              onManage: () => _openAccounts(spec),
            ),
          const SectionLabel('视频解析'),
          for (final spec in videos)
            _PlatformCard(
              spec: spec,
              accounts: accounts.where((a) => a.platform == spec.platformId).toList(),
              onLogin: () => _login(spec),
              onOpen: (items) => _openCloud(spec, items),
              onManage: () => _openAccounts(spec),
            ),
        ];

        return CustomScrollView(
          slivers: [
            buildTopBar(
              tab: MainTab.drive,
              actions: [
                IconButton(
                  icon: const Icon(Icons.swap_vert),
                  tooltip: '排序',
                  onPressed: null,
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              sliver: SliverList.list(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    items[i],
                    if (i != items.length - 1) const SizedBox(height: _gap),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 平台卡：显示登录态，点按登录或管理账号。
class _PlatformCard extends StatelessWidget {
  const _PlatformCard({
    required this.spec,
    required this.accounts,
    required this.onLogin,
    required this.onOpen,
    required this.onManage,
  });

  final LoginSpec spec;
  final List<Account> accounts;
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
    final logo = platformLogo(_logoId(spec.platformId));
    final primary = loggedIn ? accounts.first : null;

    final status = !loggedIn
        ? '未登录'
        : accounts.length == 1
            ? primary!.displayName
            : '${primary!.displayName} 等 ${accounts.length} 个账号';

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: AppShapes.of(context).large,
      ),
      child: InkWell(
        borderRadius: AppShapes.of(context).large,
        onTap: loggedIn ? () => onOpen(accounts) : onLogin,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Opacity(
                opacity: loggedIn ? 1 : 0.45,
                child: logo == null
                    ? Icon(Icons.folder_outlined, size: 40, color: scheme.primary)
                    : Image.asset(logo, width: 40, height: 40, fit: BoxFit.contain),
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
        ),
      ),
    );
  }
}
