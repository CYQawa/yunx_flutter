/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import 'login_copy.dart';

/// 登录教程弹窗：进入登录页即展示一次，正文逐行来自 [LoginCopy.tutorialLines]。
///
/// 版式对齐原版 AlertDialog：图标 Info + 标题 + 每行 bodyMedium，
/// 最后一行（通常是「有效期」提示）用 onSurfaceVariant 弱化。
class LoginTutorialDialog extends StatelessWidget {
  const LoginTutorialDialog({
    super.key,
    required this.copy,
    required this.platformName,
  });

  final LoginCopy copy;
  final String platformName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lines = copy.tutorialLines;
    return AlertDialog(
      icon: const Icon(Icons.info_outline),
      title: Text(copy.tutorialTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < lines.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == lines.length - 1 ? 0 : 8),
                child: Text(
                  copy.lineAt(i, platformName),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: i == lines.length - 1
                        ? theme.colorScheme.onSurfaceVariant
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('知道了'),
        ),
      ],
    );
  }
}

/// 手动输入 Cookie / Token / 凭据的弹窗。
///
/// [onSave] 负责真正的校验与落库，返回 true 表示保存成功（弹窗自行关闭）。
class PasteCredentialDialog extends StatefulWidget {
  const PasteCredentialDialog({
    super.key,
    required this.copy,
    required this.onSave,
  });

  final LoginCopy copy;
  final Future<bool> Function(String text) onSave;

  @override
  State<PasteCredentialDialog> createState() => _PasteCredentialDialogState();
}

class _PasteCredentialDialogState extends State<PasteCredentialDialog> {
  final _controller = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final saved = await widget.onSave(_controller.text);
      if (!mounted) return;
      if (saved) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hint = widget.copy.credentialHint;
    final canSubmit = _controller.text.trim().isNotEmpty && !_saving;

    return AlertDialog(
      title: Text(widget.copy.manualTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hint != null) ...[
              Text(
                hint,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: _controller,
              enabled: !_saving,
              minLines: 4,
              maxLines: 8,
              keyboardType: TextInputType.multiline,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: widget.copy.pasteHint,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: canSubmit ? _submit : null,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('保存'),
        ),
      ],
    );
  }
}

/// 百度「使用前请阅读」风控提示：必须勾选「我已阅读并了解上述风险」才能继续，
/// 点外部 / 返回键都关不掉（原版 `onDismissRequest = {}`）。
class RiskNoticeDialog extends StatefulWidget {
  const RiskNoticeDialog({super.key, required this.notice});

  final RiskNotice notice;

  @override
  State<RiskNoticeDialog> createState() => _RiskNoticeDialogState();
}

class _RiskNoticeDialogState extends State<RiskNoticeDialog> {
  bool _acknowledged = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final notice = widget.notice;

    return PopScope(
      canPop: false,
      child: AlertDialog(
        icon: const Icon(Icons.info_outline),
        title: Text(notice.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(notice.lead, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 10),
              Text(
                notice.detail,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                notice.footnote,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () => setState(() => _acknowledged = !_acknowledged),
                child: Row(
                  children: [
                    Checkbox(
                      value: _acknowledged,
                      onChanged: (value) =>
                          setState(() => _acknowledged = value ?? false),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        notice.ackLabel,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _acknowledged
                ? () => Navigator.of(context).pop(true)
                : null,
            child: Text(notice.confirmLabel),
          ),
        ],
      ),
    );
  }
}
