/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/network/guangya_api.dart';
import 'login_copy.dart';
import 'login_dialogs.dart';
import 'web_login_page.dart';

/// 账号密码 / 短信验证码登录（光鸭等只有 API 登录的平台）。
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

enum _LoginMode { password, sms }

class _ApiLoginPageState extends State<ApiLoginPage> {
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();

  final GuangYaApi _api = GuangYaApi();

  _LoginMode _mode = _LoginMode.password;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  /// 发码结果；为空表示还没获取验证码
  GuangYaSmsChallenge? _challenge;
  int _countdown = 0;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (_) => const LoginTutorialDialog(
          copy: guangyaLoginCopy,
          platformName: '光鸭云盘',
        ),
      );
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _accountController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  String get _phone => _accountController.text.trim();

  void _startCountdown() {
    _countdownTimer?.cancel();
    setState(() => _countdown = 60);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _countdown--;
        if (_countdown <= 0) timer.cancel();
      });
    });
  }

  Future<void> _sendCode() async {
    if (_phone.isEmpty) {
      setState(() => _error = '请填写手机号');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challenge = await _api.sendSmsCode(_phone);
      if (!mounted) return;
      setState(() {
        _challenge = challenge;
        _busy = false;
      });
      _startCountdown();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('验证码已发送')));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final credential = _mode == _LoginMode.password
          ? await _api.signIn(
              account: _phone,
              password: _passwordController.text,
            )
          : await _loginWithSms();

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

  Future<Map<String, String>> _loginWithSms() async {
    final challenge = _challenge;
    if (challenge == null) {
      throw const GuangYaException('请先获取验证码');
    }
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      throw const GuangYaException('请填写短信验证码');
    }
    return _api.smsLogin(
      phoneNumber: _phone,
      verificationId: challenge.verificationId,
      code: code,
      isUser: challenge.isUser,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPassword = _mode == _LoginMode.password;

    return Scaffold(
      appBar: AppBar(
        title: const Text('光鸭云盘登录'),
        actions: [
          IconButton(
            tooltip: '登录教程',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const LoginTutorialDialog(
                copy: guangyaLoginCopy,
                platformName: '光鸭云盘',
              ),
            ),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          SegmentedButton<_LoginMode>(
            segments: const [
              ButtonSegment(
                value: _LoginMode.password,
                label: Text('密码登录'),
              ),
              ButtonSegment(
                value: _LoginMode.sms,
                label: Text('验证码登录'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (values) => setState(() {
              _mode = values.first;
              _error = null;
            }),
          ),
          const SizedBox(height: 20),
          Text(
            isPassword
                ? '使用光鸭云盘账号密码登录（如账号未设置密码，请到官网完成设置）'
                : '使用手机号接收短信验证码登录 / 注册（新用户自动注册）',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _accountController,
            enabled: !_busy,
            keyboardType: isPassword ? TextInputType.text : TextInputType.phone,
            decoration: InputDecoration(
              labelText: isPassword ? '账号' : '手机号',
              hintText: isPassword ? '手机号 / 邮箱 / 用户名' : '请输入手机号',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          if (isPassword)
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
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _codeController,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '短信验证码',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  height: 56,
                  child: OutlinedButton(
                    onPressed:
                        _busy || _countdown > 0 ? null : _sendCode,
                    child: Text(
                      _countdown > 0 ? '$_countdown 秒' : '获取验证码',
                    ),
                  ),
                ),
              ],
            ),
          if (!isPassword && _challenge != null) ...[
            const SizedBox(height: 8),
            Text(
              _challenge!.isUser ? '已注册用户，验证后将直接登录' : '新手机号，验证后将自动注册',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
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
