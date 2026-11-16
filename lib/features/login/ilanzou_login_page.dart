/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'package:material_ui/material_ui.dart';

import '../../data/auth/account_repository.dart';
import '../../data/network/ilanzou_api.dart';
import '../../ui/snackbar.dart';
import 'login_copy.dart';
import 'login_dialogs.dart';
import 'web_login_page.dart';

/// 蓝奏云优享版登录页（账号密码，官方接口）。
///
/// 对齐 Android 版 `ILanzouLoginScreen` + `ILanzouAccountRepository.login`：
/// 设备标识 uuid 优先复用已保存的，缺失/非法才向 `/unproved/getUuid` 申请；
/// `/unproved/login` 换 appToken；随后 `/proved/user/account/map` 取昵称。
class ILanzouLoginPage extends StatefulWidget {
  const ILanzouLoginPage({super.key, this.repository, this.api});

  final AccountRepository? repository;
  final ILanzouApi? api;

  @override
  State<ILanzouLoginPage> createState() => _ILanzouLoginPageState();
}

class _ILanzouLoginPageState extends State<ILanzouLoginPage> {
  static final RegExp _uuidPattern = RegExp(r'^[A-Za-z0-9_-]{8,128}$');

  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  late final ILanzouApi _api = widget.api ?? ILanzouApi();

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
          copy: ilanzouLoginCopy,
          platformName: '蓝奏云优享版',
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

  /// 已保存账号里的设备标识（原版 `existing?.uuid?.takeIf { isValidUuid(it) }`）
  Future<String?> _existingUuid() async {
    final repository = widget.repository;
    if (repository == null) return null;
    final accounts = await repository.byPlatform('ilanzou');
    for (final account in accounts) {
      final uuid = account.credential['uuid'] ?? '';
      if (_uuidPattern.hasMatch(uuid)) return uuid;
    }
    return null;
  }

  Future<void> _submit() async {
    final account = _accountController.text.trim();
    final password = _passwordController.text;
    if (account.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入蓝奏优享账号和密码');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final uuid = await _existingUuid() ?? await _api.getUuid();
      final token = await _api.login(
        account: account,
        password: password,
        uuid: uuid,
      );
      final info = await _api.fetchAccountInfo(token, uuid);
      if (!mounted) return;
      showYunxSnackBar(context, '登录成功');
      Navigator.of(context).pop(
        LoginResult(
          credential: {
            'appToken': token,
            'uuid': uuid,
            'account': account,
            // 原版同时保存密码：appToken 失效后用它自动重新登录
            'password': password,
            if (info != null && info.userId.isNotEmpty) 'userId': info.userId,
            if (info != null && info.account.isNotEmpty) 'mapAccount': info.account,
          },
          nickname: (info?.nickname ?? '').isEmpty
              ? account
              : info!.nickname,
        ),
      );
    } on ILanzouException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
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
        title: const Text('蓝奏云优享版登录'),
        actions: [
          IconButton(
            tooltip: '登录教程',
            onPressed: _saving
                ? null
                : () => showDialog<void>(
                      context: context,
                      builder: (_) => const LoginTutorialDialog(
                        copy: ilanzouLoginCopy,
                        platformName: '蓝奏云优享版',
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
            '使用蓝奏云优享版账号密码登录（登录后会保存密码，用于凭据过期后自动重新登录）',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _accountController,
            enabled: !_saving,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(
              labelText: '用户名',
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
                icon: Icon(
                  _obscure ? Icons.visibility : Icons.visibility_off,
                ),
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
