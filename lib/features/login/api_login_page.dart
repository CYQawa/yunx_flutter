/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../data/network/guangya_api.dart';
import 'web_login_page.dart';

/// 账号密码登录（光鸭 / 迅雷等只提供 API 登录的平台）。
class ApiLoginPage extends StatefulWidget {
  const ApiLoginPage({
    super.key,
    required this.platformId,
    required this.displayName,
  });

  final String platformId;
  final String displayName;

  @override
  State<ApiLoginPage> createState() => _ApiLoginPageState();
}

class _ApiLoginPageState extends State<ApiLoginPage> {
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final account = _accountController.text.trim();
    final password = _passwordController.text;
    if (account.isEmpty || password.isEmpty) {
      setState(() => _error = '请填写账号和密码');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final credential = switch (widget.platformId) {
        'guangya' => await GuangYaApi().signIn(
            account: account,
            password: password,
          ),
        _ => throw UnsupportedError(widget.platformId),
      };

      if (!mounted) return;
      Navigator.of(context).pop(
        LoginResult(
          credential: credential,
          nickname: credential['nickname'] ?? credential['account'] ?? '已登录',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text('${widget.displayName}账号登录')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            widget.platformId == 'guangya'
                ? '使用光鸭云盘手机号 / 邮箱账号登录'
                : '使用迅雷账号密码登录',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _accountController,
            enabled: !_busy,
            decoration: const InputDecoration(
              labelText: '账号',
              hintText: '手机号或邮箱',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _passwordController,
            enabled: !_busy,
            obscureText: _obscure,
            decoration: InputDecoration(
              labelText: '密码',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('登录'),
            ),
          ),
        ],
      ),
    );
  }
}
