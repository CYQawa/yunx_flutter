/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../data/network/cookie_text.dart';
import '../../ui/snackbar.dart';
import 'login_copy.dart';
import 'login_dialogs.dart';
import 'login_spec.dart';
import 'web_login_page.dart';

/// 只能手动粘贴 Cookie 的平台（Pixiv）：不提供内置网页登录。
///
/// 版式对齐原版 `VideoLoginScreen` 的 manualCookieOnly 分支：
/// 「为什么没有网页登录」说明卡 + Cookie 输入框 + 获取方法 + 保存。
class ManualCookiePage extends StatefulWidget {
  const ManualCookiePage({super.key, required this.spec});

  final LoginSpec spec;

  @override
  State<ManualCookiePage> createState() => _ManualCookiePageState();
}

class _ManualCookiePageState extends State<ManualCookiePage> {
  final _controller = TextEditingController();
  bool _saving = false;

  LoginCopy get copy => widget.spec.copy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (_) => LoginTutorialDialog(
          copy: copy,
          platformName: widget.spec.displayName,
        ),
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cookie = normalizePastedCookie(_controller.text);
    if (cookie.isEmpty) return;
    setState(() => _saving = true);
    try {
      final credential = <String, String>{'cookie': cookie};
      if (!widget.spec.isPlausible(credential)) {
        if (mounted) showYunxSnackBar(context, 'Cookie 无效或已过期，请重新复制');
        return;
      }
      final validate = widget.spec.validate;
      final nickname = validate == null ? '已登录' : await validate(credential);
      if (!mounted) return;
      if (nickname == null) {
        showYunxSnackBar(context, 'Cookie 无效或已过期，请重新复制');
        return;
      }
      showYunxSnackBar(context, '登录成功');
      Navigator.of(context).pop(
        LoginResult(credential: credential, nickname: nickname),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(widget.spec.title)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            color: scheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, size: 20, color: scheme.primary),
                      const SizedBox(width: 8),
                      Text(
                        '为什么没有网页登录',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    copy.formatReason(widget.spec.displayName),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Cookie',
            style: theme.textTheme.labelMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            minLines: 4,
            maxLines: 12,
            keyboardType: TextInputType.multiline,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: '粘贴 Cookie…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            copy.formatHowto(widget.spec.displayName),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed:
                  _controller.text.trim().isEmpty || _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('保存'),
            ),
          ),
        ],
      ),
    );
  }
}
