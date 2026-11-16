/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth/account_repository.dart';
import '../../ui/platform_logo.dart';
import '../../ui/snackbar.dart';
import '../login/login_spec.dart';

/// 网盘账号弹窗：登录信息（含复制 Cookie）+ 多账号管理。
///
/// 对齐原版 `*AccountSheet`：顶部账号信息、登录信息卡（登录时间 / 凭据预览 /
/// 展开全部 / 复制）、账号列表（主账号 / 备注 / 退出 / 添加账号）。
class AccountSheet extends StatefulWidget {
  const AccountSheet({
    super.key,
    required this.spec,
    required this.repository,
    required this.onAddAccount,
  });

  final LoginSpec spec;
  final AccountRepository repository;

  /// 点「添加账号」：关掉弹窗后走该平台原来的登录入口
  final VoidCallback onAddAccount;

  @override
  State<AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<AccountSheet> {
  late Future<List<Account>> _future =
      widget.repository.byPlatform(widget.spec.platformId);

  bool _expanded = false;

  static const int _previewLimit = 200;

  void _reload() {
    setState(() {
      _future = widget.repository.byPlatform(widget.spec.platformId);
    });
  }

  String get _credentialLabel => widget.spec.copy.credentialLabel;

  String _credentialOf(Account account) {
    final credential = account.credential;
    return switch (_credentialLabel) {
      'Cookie' => credential['cookie'] ?? '',
      'appToken' => credential['appToken'] ?? '',
      _ => credential['accessToken'] ?? '',
    };
  }

  String get _copiedMessage => switch (_credentialLabel) {
        'Cookie' => 'Cookie 已复制',
        'appToken' => 'appToken 已复制',
        _ => 'Token 已复制',
      };

  void _copy(Account account) {
    final text = _credentialOf(account);
    if (text.isEmpty) return;
    Clipboard.setData(ClipboardData(text: text));
    showYunxSnackBar(context, _copiedMessage);
  }

  Future<void> _rename(Account account) async {
    final controller = TextEditingController(text: account.remark);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('重命名备注'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '备注',
                hintText: '留空则显示昵称',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '同一网盘登录多个账号时，备注能帮你区分（清空备注则显示昵称）。',
              style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result == null) return;
    await widget.repository.updateRemark(account.id, result);
    if (mounted) _reload();
  }

  Future<void> _remove(Account account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('退出该账号'),
        content: Text(
          '确定要退出「${account.displayName}」吗？'
          '只清除这一个账号在本机的登录凭证，其他账号不受影响。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.repository.delete(account.id);
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return FutureBuilder<List<Account>>(
      future: _future,
      builder: (context, snapshot) {
        final accounts = snapshot.data ?? const <Account>[];
        if (snapshot.connectionState == ConnectionState.done &&
            accounts.isEmpty) {
          // 最后一个账号被退出后没有内容可展示，自动关闭
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.of(context).maybePop();
          });
        }
        final primary = accounts.isEmpty
            ? null
            : accounts.firstWhere(
                (a) => a.isPrimary,
                orElse: () => accounts.first,
              );
        final credential = primary == null ? '' : _credentialOf(primary);
        final truncated = credential.length > _previewLimit;
        final preview = _expanded || !truncated
            ? credential
            : '${credential.substring(0, _previewLimit)}…';
        final logo = platformLogo(widget.spec.platformId.split(':').last);

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: scheme.primaryContainer,
                          foregroundImage: logo == null ? null : AssetImage(logo),
                          child: logo == null
                              ? Text(
                                  widget.spec.displayName.characters.first,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: scheme.onPrimaryContainer,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                primary?.displayName ?? widget.spec.displayName,
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w500),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: scheme.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${widget.spec.displayName} · 已登录',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text(
                      '登录信息',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      elevation: 0,
                      margin: EdgeInsets.zero,
                      color: scheme.surfaceContainerLow,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _InfoRow(
                              label: '登录时间',
                              value: _formatTime(primary?.updatedAt),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _credentialLabel,
                              style: theme.textTheme.labelMedium
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              preview.isEmpty ? '—' : preview,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                height: 15 / 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (truncated)
                                  TextButton(
                                    onPressed: () => setState(
                                        () => _expanded = !_expanded),
                                    child: Text(_expanded ? '收起' : '展开全部'),
                                  ),
                                TextButton.icon(
                                  onPressed: primary == null
                                      ? null
                                      : () => _copy(primary),
                                  icon: const Icon(Icons.copy, size: 16),
                                  label: const Text('复制'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      '账号（${accounts.length}）',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      elevation: 0,
                      margin: EdgeInsets.zero,
                      color: scheme.surfaceContainerLow,
                      child: Column(
                        children: [
                          for (var i = 0; i < accounts.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _AccountRow(
                              account: accounts[i],
                              onSetPrimary: () async {
                                await widget.repository.setPrimary(
                                  widget.spec.platformId,
                                  accounts[i].id,
                                );
                                if (mounted) _reload();
                              },
                              onRename: () => _rename(accounts[i]),
                              onRemove: () => _remove(accounts[i]),
                            ),
                          ],
                          if (accounts.isNotEmpty) const Divider(height: 1),
                          InkWell(
                            onTap: () {
                              Navigator.of(context).pop();
                              widget.onAddAccount();
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.add, size: 20, color: scheme.primary),
                                  const SizedBox(width: 12),
                                  Text(
                                    '添加账号',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '主账号用于列目录、转存、上传等需要单一身份的操作；'
                      '开启「多账号下载」后，下载会自动用上同一网盘的其他账号。',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _formatTime(DateTime? time) {
    if (time == null) return '—';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}';
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: theme.textTheme.labelMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: Text(value, style: theme.textTheme.bodyMedium),
        ),
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.account,
    required this.onSetPrimary,
    required this.onRename,
    required this.onRemove,
  });

  final Account account;
  final VoidCallback onSetPrimary;
  final VoidCallback onRename;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return InkWell(
      // 主账号用于需要单一身份的操作，点一下就能换
      onTap: account.isPrimary ? null : onSetPrimary,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              account.isPrimary ? Icons.star : Icons.star_border,
              size: 20,
              color: account.isPrimary ? scheme.primary : scheme.outline,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(account.displayName, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 2),
                  Text(
                    account.isPrimary ? '主账号' : '点一下设为主账号',
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: '账号操作',
              onSelected: (value) {
                switch (value) {
                  case 'remark':
                    onRename();
                  case 'remove':
                    onRemove();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'remark', child: Text('重命名备注')),
                PopupMenuItem(value: 'remove', child: Text('退出该账号')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
