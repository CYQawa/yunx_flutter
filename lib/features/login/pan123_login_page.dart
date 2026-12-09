/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../data/network/credential_text.dart';
import '../../data/network/pan123_api.dart';
import 'login_copy.dart';
import 'login_dialogs.dart';
import 'login_spec.dart';
import 'web_login_page.dart';

enum _Pan123Mode { web, password }

/// 123 云盘登录：网页登录与账号密码 API 登录并存。
class Pan123LoginPage extends StatefulWidget {
  const Pan123LoginPage({super.key, required this.spec});

  final LoginSpec spec;

  @override
  State<Pan123LoginPage> createState() => _Pan123LoginPageState();
}

class _Pan123LoginPageState extends State<Pan123LoginPage> {
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  final Pan123Api _api = Pan123Api();

  _Pan123Mode _mode = AppPlatform.supportsWebView
      ? _Pan123Mode.web
      : _Pan123Mode.password;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (_) => const LoginTutorialDialog(
          copy: pan123LoginCopy,
          platformName: '123 云盘',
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

  Future<void> _openWeb() async {
    if (!AppPlatform.supportsWebView) return;
    final result = await Navigator.of(context).push<LoginResult>(
      MaterialPageRoute(builder: (_) => WebLoginPage(spec: widget.spec)),
    );
    if (result != null && mounted) Navigator.of(context).pop(result);
  }

  Future<void> _submitPassword() async {
    if (_busy) return;
    final account = _accountController.text.trim();
    final password = _passwordController.text;
    if (account.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入账号和密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await _api.passwordLogin(
      account: account,
      password: password,
    );
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _busy = false;
        _error = result.message;
      });
      return;
    }
    final token = normalizeCredentialValue(result.token!);
    final nickname = await _api.fetchNickname(token);
    if (!mounted) return;
    if (token.isEmpty) {
      setState(() {
        _busy = false;
        _error = '123 登录失败，请检查账号和密码后重试';
      });
      return;
    }
    Navigator.of(context).pop(
      LoginResult(
        credential: {'accessToken': token},
        nickname: nickname?.trim().isNotEmpty == true
            ? nickname!.trim()
            : account,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isWeb = _mode == _Pan123Mode.web;

    return Scaffold(
      appBar: AppBar(
        title: const Text('123 云盘登录'),
        actions: [
          IconButton(
            tooltip: '登录教程',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const LoginTutorialDialog(
                copy: pan123LoginCopy,
                platformName: '123 云盘',
              ),
            ),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        children: [
          if (AppPlatform.supportsWebView)
            SegmentedButton<_Pan123Mode>(
              segments: const [
                ButtonSegment(
                  value: _Pan123Mode.web,
                  icon: Icon(Icons.language),
                  label: Text('网页登录'),
                ),
                ButtonSegment(
                  value: _Pan123Mode.password,
                  icon: Icon(Icons.password_outlined),
                  label: Text('账号密码'),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (values) => setState(() {
                _mode = values.first;
                _error = null;
              }),
            ),
          const SizedBox(height: 24),
          if (isWeb) ...[
            Icon(
              Icons.open_in_browser_outlined,
              size: 56,
              color: scheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              '在 123 云盘网页完成登录',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '网页登录会自动读取 authorToken。遇到滑块或安全验证时使用这种方式。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _busy ? null : _openWeb,
              icon: const Icon(Icons.login),
              label: const Text('前往网页登录'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
            ),
          ] else ...[
            Text(
              '使用 123 云盘账号密码登录',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              AppPlatform.supportsWebView
                  ? '部分账号会要求安全验证；遇到时请改用网页登录。'
                  : '部分账号会要求安全验证；桌面版遇到时请稍后重试。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _accountController,
              enabled: !_busy,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              decoration: const InputDecoration(
                labelText: '账号',
                hintText: '手机号 / 邮箱 / 用户名',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passwordController,
              enabled: !_busy,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _submitPassword(),
              decoration: InputDecoration(
                labelText: '密码',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _obscure ? '显示密码' : '隐藏密码',
                  onPressed: _busy
                      ? null
                      : () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.error,
                ),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submitPassword,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('登录'),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            '登录凭证只保存在本机，用于解析和下载 123 云盘文件。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
          ),
        ],
      ),
    );
  }
}
