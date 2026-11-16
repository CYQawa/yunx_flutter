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
import '../../ui/platform_logo.dart';
import '../../ui/section_label.dart';
import '../login/api_login_page.dart';
import '../login/login_registry.dart';
import '../login/login_spec.dart';
import '../login/web_login_page.dart';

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

  Future<void> _login(LoginSpec spec) async {
    final result = await Navigator.of(context).push<LoginResult>(
      MaterialPageRoute(
        builder: (_) => spec.apiOnly
            ? ApiLoginPage(
                platformId: spec.platformId,
                displayName: spec.displayName,
              )
            : WebLoginPage(spec: spec),
      ),
    );
    if (result == null) return;
    await _repo.upsert(
      id: '${spec.platformId}:${DateTime.now().millisecondsSinceEpoch}',
      platform: spec.platformId,
      nickname: result.nickname,
      kind: spec.kind,
      credential: result.credential,
    );
    _reload();
  }

  Future<void> _openAccounts(LoginSpec spec, List<Account> accounts) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${spec.displayName}账号',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        Navigator.of(sheetContext).pop();
                        await _login(spec);
                      },
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('添加'),
                    ),
                  ],
                ),
              ),
              for (final account in accounts)
                ListTile(
                  leading: Icon(
                    account.isPrimary ? Icons.star : Icons.person_outline,
                    color: account.isPrimary
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(account.displayName),
                  subtitle: Text(
                    account.status == AccountStatus.invalid
                        ? '凭证已失效，请重新登录'
                        : '${account.kind == CredentialKind.cookie ? "Cookie" : "Token"} 登录',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      switch (value) {
                        case 'primary':
                          await _repo.setPrimary(spec.platformId, account.id);
                        case 'remark':
                          await _editRemark(account, sheetContext);
                        case 'delete':
                          await _repo.delete(account.id);
                      }
                      if (sheetContext.mounted) setSheetState(() {});
                      _reload();
                    },
                    itemBuilder: (context) => [
                      if (!account.isPrimary)
                        const PopupMenuItem(
                          value: 'primary',
                          child: Text('设为主账号'),
                        ),
                      const PopupMenuItem(value: 'remark', child: Text('修改备注')),
                      const PopupMenuItem(value: 'delete', child: Text('退出登录')),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editRemark(Account account, BuildContext sheetContext) async {
    final controller = TextEditingController(text: account.remark);
    final result = await showDialog<String>(
      context: sheetContext,
      builder: (context) => AlertDialog(
        title: const Text('修改备注'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '例如：主号、小号'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result != null) await _repo.updateRemark(account.id, result);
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
              onManage: (list) => _openAccounts(spec, list),
            ),
          const SectionLabel('视频解析'),
          for (final spec in videos)
            _PlatformCard(
              spec: spec,
              accounts: accounts.where((a) => a.platform == spec.platformId).toList(),
              onLogin: () => _login(spec),
              onManage: (list) => _openAccounts(spec, list),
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
    required this.onManage,
  });

  final LoginSpec spec;
  final List<Account> accounts;
  final VoidCallback onLogin;
  final void Function(List<Account>) onManage;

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
        onTap: loggedIn ? () => onManage(accounts) : onLogin,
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
                onPressed: loggedIn ? () => onManage(accounts) : onLogin,
                child: Text(loggedIn ? '管理' : '登录'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
