/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/backup/auth_backup_service.dart';

class ExportAuthResult {
  const ExportAuthResult({this.fileName, this.error});

  final String? fileName;
  final String? error;
}

/// 导出认证信息弹窗；成功后返回文件名，失败返回错误文案。
Future<ExportAuthResult?> showExportAuthDialog(
  BuildContext context,
  AuthBackupService service,
) {
  return showDialog<ExportAuthResult>(
    context: context,
    builder: (_) => _ExportAuthDialog(service: service),
  );
}

/// 加密备份的解密密码弹窗；返回密码，取消返回 null。
Future<String?> showImportPasswordDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (_) => const _ImportPasswordDialog(),
  );
}

class _ExportAuthDialog extends StatefulWidget {
  const _ExportAuthDialog({required this.service});

  final AuthBackupService service;

  @override
  State<_ExportAuthDialog> createState() => _ExportAuthDialogState();
}

class _ExportAuthDialogState extends State<_ExportAuthDialog> {
  final _password = TextEditingController();
  bool _onlyLoggedIn = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_password.text.length < 8 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final name = await widget.service.export(
        password: _password.text,
        loggedInOnly: _onlyLoggedIn,
      );
      if (!mounted) return;
      if (name == null) {
        // 桌面保存对话框被取消：留在弹窗里，不提示成功也不报错。
        setState(() => _busy = false);
        return;
      }
      Navigator.of(context).pop(ExportAuthResult(fileName: name));
    } on AuthBackupException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '导出失败';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _password.text.length >= 8 && !_busy;
    return AlertDialog(
      title: const Text('导出认证信息'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('设置至少 8 位密码对认证文件进行 AES 加密。密码请务必牢记，丢失无法找回。'),
            const SizedBox(height: 16),
            TextField(
              controller: _password,
              obscureText: true,
              enabled: !_busy,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: '加密密码（至少 8 位）'),
            ),
            const SizedBox(height: 16),
            Text('导出范围', style: Theme.of(context).textTheme.labelMedium),
            _ScopeOption(
              label: '仅导出当前已登录的账号',
              selected: _onlyLoggedIn,
              onTap: _busy ? null : () => setState(() => _onlyLoggedIn = true),
            ),
            _ScopeOption(
              label: '导出全部绑定的账号',
              selected: !_onlyLoggedIn,
              onTap: _busy ? null : () => setState(() => _onlyLoggedIn = false),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: canSubmit ? _submit : null,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('导出'),
        ),
      ],
    );
  }
}

class _ScopeOption extends StatelessWidget {
  const _ScopeOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 20,
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    );
  }
}

class _ImportPasswordDialog extends StatefulWidget {
  const _ImportPasswordDialog();

  @override
  State<_ImportPasswordDialog> createState() => _ImportPasswordDialogState();
}

class _ImportPasswordDialogState extends State<_ImportPasswordDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('导入认证信息'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('该备份文件已加密，请输入导出时设置的密码进行解密。'),
          const SizedBox(height: 16),
          TextField(
            controller: _password,
            obscureText: true,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            onSubmitted: (v) {
              if (v.isNotEmpty) Navigator.of(context).pop(v);
            },
            decoration: const InputDecoration(labelText: '解密密码'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _password.text.isEmpty
              ? null
              : () => Navigator.of(context).pop(_password.text),
          child: const Text('解密并导入'),
        ),
      ],
    );
  }
}

/// 简单全屏加载框，close 时自动关掉。
class AuthBackupLoadingDialog extends StatefulWidget {
  const AuthBackupLoadingDialog({super.key, required this.text});

  final String text;

  @override
  State<AuthBackupLoadingDialog> createState() =>
      _AuthBackupLoadingDialogState();
}

class _AuthBackupLoadingDialogState extends State<AuthBackupLoadingDialog> {
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(widget.text)),
          ],
        ),
      ),
    );
  }
}

Future<void> showAuthBackupLoading(BuildContext context, String text) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AuthBackupLoadingDialog(text: text),
  );
}

void dismissAuthBackupLoading(BuildContext context) {
  final navigator = Navigator.of(context, rootNavigator: true);
  if (navigator.canPop()) navigator.pop();
}

/// 兼容不需要等待的调用方。
Future<void> closeAuthBackupLoading(BuildContext context) async {
  dismissAuthBackupLoading(context);
}

/// 让 loading dialog 至少渲染一帧，避免同步完成时 pop 顺序错乱。
Future<void> settleAuthBackupLoading() =>
    Future<void>.delayed(const Duration(milliseconds: 120));

// 保留 `dart:async` 的 Future 类型可读性；实际不启动定时任务。
typedef BackupAsync = Future<void>;
