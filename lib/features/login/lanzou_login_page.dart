/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../data/network/lanzou_api.dart';
import '../../ui/snackbar.dart';
import 'login_copy.dart';
import 'login_dialogs.dart';
import 'web_login_page.dart';

/// 蓝奏云登录页（账号密码，官方接口）。
///
/// 对齐 Android 版 `LanzouLoginScreen` + `LanzouApi.login`：官方账号页表单登录，
/// 遇到 JS 人机校验自动计算 `acw_sc__v2` 后重试，成功后落库 `ylogin` 等 Cookie。
class LanzouLoginPage extends StatefulWidget {
  const LanzouLoginPage({super.key, this.api});

  final LanzouApi? api;

  @override
  State<LanzouLoginPage> createState() => _LanzouLoginPageState();
}

class _LanzouLoginPageState extends State<LanzouLoginPage> {
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  late final LanzouApi _api = widget.api ?? LanzouApi();

  bool _obscure = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (_) => const LoginTutorialDialog(
          copy: lanzouLoginCopy,
          platformName: '蓝奏云',
        ),
      );
    });
  }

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
      setState(() => _error = '请输入蓝奏云账号和密码');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final cookie = await _api.login(account: account, password: password);
      if (!mounted) return;
      showYunxSnackBar(context, '登录成功');
      Navigator.of(context).pop(
        LoginResult(
          credential: {'cookie': cookie},
          nickname: account,
        ),
      );
    } on LanzouException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(() =>
            _error = error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final canSubmit = _accountController.text.trim().isNotEmpty &&
        _passwordController.text.isNotEmpty &&
        !_saving;

    return Scaffold(
      appBar: AppBar(
        title: const Text('蓝奏云登录'),
        actions: [
          IconButton(
            tooltip: '登录教程',
            onPressed: _saving
                ? null
                : () => showDialog<void>(
                      context: context,
                      builder: (_) => const LoginTutorialDialog(
                        copy: lanzouLoginCopy,
                        platformName: '蓝奏云',
                      ),
                    ),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            '使用蓝奏云账号密码登录（官方接口，自动通过人机校验）',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _accountController,
            enabled: !_saving,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(
              labelText: '用户名 / 账号 / 手机号',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _passwordController,
            enabled: !_saving,
            obscureText: _obscure,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              labelText: '密码',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscure ? '显示密码' : '隐藏密码',
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: canSubmit ? _submit : null,
              child: _saving
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 8),
                        Text('登录中…'),
                      ],
                    )
                  : const Text('登录'),
            ),
          ),
        ],
      ),
    );
  }
}
