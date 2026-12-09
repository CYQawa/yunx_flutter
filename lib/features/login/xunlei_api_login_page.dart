/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../data/auth/account_repository.dart';
import '../../data/network/xunlei_api.dart';
import '../../data/system/open_url.dart';
import '../../data/network/xunlei_device_store.dart';
import '../../data/network/xunlei_web_credential.dart';
import '../../ui/snackbar.dart';
import 'login_registry.dart';
import 'web_login_page.dart';
import 'xunlei_verify_page.dart';

enum _LoginMode { password, sms }

/// 迅雷账号登录页（账号密码 / 短信 / 安全验证）。
///
/// 严格对齐 Android 版 `XunleiLoginScreen` + `XunleiAccountViewModel`：
/// - 密码登录被风控拦下（review_panel / 1007）→ 切到「安全验证」步骤补短信验证码；
/// - reviewurl 自带 creditkey 时直接进入短信步骤（不自动发码），否则走自有 sendsms；
/// - 短信登录是一等入口，不依赖密码登录失败；
/// - 「网页登录」入口保留（扫码 / 验证码在官网页面完成）。
class XunleiApiLoginPage extends StatefulWidget {
  const XunleiApiLoginPage({super.key, this.repository, this.api});

  final AccountRepository? repository;
  final XunleiApi? api;

  @override
  State<XunleiApiLoginPage> createState() => _XunleiApiLoginPageState();
}

class _XunleiApiLoginPageState extends State<XunleiApiLoginPage> {
  static const Duration _smsResendCooldown = Duration(seconds: 60);

  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _mobileController = TextEditingController();
  final _codeController = TextEditingController();

  late final XunleiApi _api = widget.api ?? XunleiApi();
  late final XunleiDeviceStore _deviceStore =
      XunleiDeviceStore(widget.repository?.database);

  _LoginMode _mode = _LoginMode.password;

  XunleiLoginStep? _step;
  String? _error;
  bool _passwordVisible = false;
  bool _sendingSms = false;
  bool _smsSent = false;
  DateTime? _cooldownUntil;
  Timer? _cooldownTimer;
  int _cooldown = 0;
  bool _busy = false;

  String _lastUsername = '';
  String _lastPassword = '';

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _usernameController.dispose();
    _passwordController.dispose();
    _mobileController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  /// 切换登录方式：清掉上一步的中间态，避免把旧 creditkey/token 带进新流程
  void _switchMode(_LoginMode target) {
    if (_mode == target) return;
    // 密码登录被风控拦下时，手机号大概率就是账号本身，切到短信模式顺手带过去
    if (target == _LoginMode.sms && _mobileController.text.trim().isEmpty) {
      _mobileController.text = _usernameController.text.trim();
    }
    setState(() {
      _mode = target;
      _step = null;
      _smsSent = false;
      _error = null;
    });
  }

  void _showError(String message) {
    setState(() => _error = message);
    showYunxSnackBar(context, message);
  }

  void _complete(LoginResult result) {
    if (!mounted) return;
    showYunxSnackBar(context, '登录成功');
    Navigator.of(context).pop(result);
  }

  /// 换 token + 落库所需的凭证（对应 `finishLogin` / `loginWithSms`）
  Future<LoginResult?> _finishLogin(XunleiLoginStep step, String username) async {
    if (step.sessionId.isEmpty) return null;
    final device = await _deviceStore.ensure();
    // meta.user_id 用响应里的真实值：空会拿到降级 token
    final captchaToken = await _api.initCaptcha(
          device: device,
          username: username,
          userId: step.userId,
        ) ??
        '';
    final tokens = await _api.exchangeToken(
      sessionId: step.sessionId,
      device: device,
      captchaToken: captchaToken,
    );
    if (tokens == null) return null;
    return LoginResult(
      credential: {
        'accessToken': tokens.$1,
        'refreshToken': tokens.$2,
        'deviceId': device.deviceId,
        'captchaToken': captchaToken,
      },
      nickname: step.nickname.isEmpty ? '迅雷用户' : step.nickname,
    );
  }

  /// 账号密码登录
  Future<void> _loginWithPassword() async {
    if (_busy) return;
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) return;
    _lastUsername = username;
    _lastPassword = password;
    setState(() {
      _busy = true;
      _step = null;
      _smsSent = false;
      _error = null;
    });

    try {
      final XunleiLoginStep step;
      try {
        step = await _api.loginWithPassword(
          username: username,
          password: password,
          device: await _deviceStore.ensure(),
        );
      } catch (_) {
        _showError('登录失败，请检查网络后重试');
        return;
      }

      if (step.needSms) {
        // 触发安全验证：优先用 reviewurl 里的 creditkey（风控响应自带），否则走自有 sendSms
        final review = XunleiApi.parseReviewUrl(step.reviewUrl);
        final creditKey = review['creditkey'] ?? '';
        if (creditKey.isNotEmpty) {
          setState(() {
            _step = XunleiLoginStep(
              needSms: true,
              smsCreditKey: creditKey,
              smsToken: review['token'] ?? '',
              reviewUrl: step.reviewUrl,
              message: step.message,
            );
            _smsSent = false;
          });
        } else {
          final smsStep = await _api.sendSms(
            mobile: username,
            device: await _deviceStore.ensure(),
          );
          if (smsStep.smsCreditKey.isNotEmpty) {
            setState(() {
              _smsSent = true;
              _step = smsStep;
            });
            _startCooldown();
          } else {
            _showError(smsStep.message.isEmpty
                ? '短信发送失败，请重试或检查网络'
                : smsStep.message);
            setState(() {
              _step = step.copyWith(message: '短信发送失败');
            });
          }
        }
      } else if (step.sessionKey.isNotEmpty && step.sessionId.isNotEmpty) {
        final result = await _finishLogin(step, username);
        if (result == null) {
          _showError('登录失败，无法换取凭证');
        } else {
          _complete(result);
        }
      } else {
        _showError(step.message.isEmpty ? '登录失败，请检查账号密码' : step.message);
      }
    } catch (_) {
      _showError('登录失败，请检查网络后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startCooldown() {
    _cooldownUntil = DateTime.now().add(_smsResendCooldown);
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final until = _cooldownUntil;
      final left = until == null
          ? 0
          : until.difference(DateTime.now()).inSeconds.clamp(0, 3600);
      setState(() => _cooldown = left);
      if (left == 0) _cooldownTimer?.cancel();
    });
  }

  /// 发送短信验证码（密码登录触发验证后 / 短信登录第一步，两条流程共用）
  Future<void> _sendSms(String mobile) async {
    if (_sendingSms) return;
    setState(() {
      _sendingSms = true;
      _error = null;
    });
    try {
      final step = await _api.sendSms(
        mobile: mobile.trim(),
        device: await _deviceStore.ensure(),
      );
      if (!mounted) return;
      if (step.smsCreditKey.isNotEmpty) {
        setState(() {
          _smsSent = true;
          _step = step;
        });
        // 冷却从「服务端确认发出」开始算，失败则允许立刻重试
        _startCooldown();
      } else {
        setState(() => _step = step);
        _showError(step.message);
      }
    } catch (_) {
      _showError('短信发送失败，请检查网络后重试');
    } finally {
      // 必须放 finally：中途抛异常时按钮上的转圈要能停
      if (mounted) setState(() => _sendingSms = false);
    }
  }

  /// 短信验证码登录并完成
  Future<void> _loginWithSmsStep({
    required String mobile,
    required String code,
    required String creditKey,
    required String smsToken,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final step = await _api.smsLogin(
        mobile: mobile.trim(),
        smsCode: code.trim(),
        creditKey: creditKey,
        smsToken: smsToken,
        device: await _deviceStore.ensure(),
      );
      final result = await _finishLogin(step, mobile.trim());
      if (result == null) {
        _showError('验证码校验失败');
      } else {
        _complete(result);
      }
    } catch (_) {
      _showError('登录失败，请检查网络后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 应用内验证（短信发不出时的兜底）：设备已验证受信任后自动重试密码登录
  Future<void> _openVerify(String reviewUrl) async {
    final device = await _deviceStore.ensure();
    if (!mounted) return;
    final success = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => XunleiVerifyPage(
          verifyUrl: reviewUrl,
          deviceId: device.deviceSign,
        ),
      ),
    );
    if (!mounted) return;
    if (success == true) {
      showYunxSnackBar(context, '验证完成，正在自动登录…');
      if (_lastUsername.isNotEmpty && _lastPassword.isNotEmpty) {
        await _loginWithPassword();
      }
    } else {
      showYunxSnackBar(context, '验证未完成，请重试');
    }
  }

  /// 网页登录：拿到网页凭证后先校验再返回
  Future<void> _openWebLogin() async {
    if (!AppPlatform.supportsWebView) return;
    final result = await Navigator.of(context).push<LoginResult>(
      MaterialPageRoute(builder: (_) => WebLoginPage(spec: xunleiWebSpec)),
    );
    if (result == null || !mounted) return;
    // 记下登录方式：网页 token 只能用网页 OAuth 客户端刷新
    _complete(
      LoginResult(
        credential: {
          ...result.credential,
          'authType': XunleiWebCredential.authType,
        },
        nickname: result.nickname,
      ),
    );
  }

  Future<void> _openSetPassword() async {
    // 未设置密码：跳转迅雷官网设置页（交由系统浏览器打开）
    await openExternalUrl('https://i.xunlei.com/xluser/validate/findpwd_acc.html');
  }

  bool get _needSmsStep => _mode == _LoginMode.password && (_step?.needSms ?? false);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('迅雷网盘登录')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          SegmentedButton<_LoginMode>(
            segments: const [
              ButtonSegment(value: _LoginMode.password, label: Text('账号密码')),
              ButtonSegment(value: _LoginMode.sms, label: Text('短信登录')),
            ],
            selected: {_mode},
            onSelectionChanged: (values) => _switchMode(values.first),
          ),
          const SizedBox(height: 16),
          if (_mode == _LoginMode.password) ...[
            Text(
              _needSmsStep ? '安全验证' : '使用迅雷账号登录',
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              _needSmsStep
                  ? (_smsSent
                      ? '账号密码登录触发安全验证，验证码已发送至 '
                          '${_usernameController.text.trim()}'
                      : '账号密码登录触发安全验证，请点击下方「发送验证码」')
                  : '输入手机号 / 邮箱与密码，支持解析与下载分享文件',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ] else ...[
            Text(
              '短信验证码登录',
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              '无需密码：输入手机号获取验证码即可登录（没设过密码、忘记密码都走这里）',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 16),
          if (_needSmsStep) ..._buildSmsVerifyStep(theme),
          if (_mode == _LoginMode.sms) ..._buildSmsLoginStep(theme),
          if (_mode == _LoginMode.password && !_needSmsStep)
            ..._buildPasswordStep(theme),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
          if (AppPlatform.supportsWebView) ...[
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _openWebLogin,
                icon: const Icon(Icons.language, size: 18),
                label: const Text('网页登录（扫码 / 验证码）'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '在应用内打开迅雷网页版登录，登录态自动保存；收不到短信或密码登录被拦截时用这个最稳',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          if (_mode == _LoginMode.password && !_needSmsStep)
            Center(
              child: TextButton(
                onPressed: _busy ? null : _openSetPassword,
                child: Text(
                  '未设置密码，点我前往设置',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: scheme.primary),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildPasswordStep(ThemeData theme) => [
        TextField(
          controller: _usernameController,
          enabled: !_busy,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: '手机号 / 邮箱',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.phone_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _passwordController,
          enabled: !_busy,
          obscureText: !_passwordVisible,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: '密码',
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              tooltip: _passwordVisible ? '隐藏密码' : '显示密码',
              onPressed: () =>
                  setState(() => _passwordVisible = !_passwordVisible),
              icon: Icon(
                _passwordVisible ? Icons.visibility_off : Icons.visibility,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: FilledButton(
            onPressed:
                _busy || _usernameController.text.trim().isEmpty || _passwordController.text.isEmpty
                    ? null
                    : _loginWithPassword,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('登录'),
          ),
        ),
      ];

  List<Widget> _buildSmsVerifyStep(ThemeData theme) {
    final step = _step!;
    return [
      TextField(
        controller: _codeController,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: '短信验证码',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.shield_outlined),
        ),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 48,
        child: FilledButton(
          onPressed: _busy || _codeController.text.trim().isEmpty
              ? null
              : () => _loginWithSmsStep(
                    mobile: _usernameController.text.trim(),
                    code: _codeController.text,
                    creditKey: step.smsCreditKey,
                    smsToken: step.smsToken,
                  ),
          child: const Text('验证并登录'),
        ),
      ),
      const SizedBox(height: 8),
      _SmsSendButton(
        sent: _smsSent,
        sending: _sendingSms,
        cooldown: _cooldown,
        onSend: () => _sendSms(_usernameController.text.trim()),
      ),
      Text(
        '若始终收不到短信，请确认手机号正确，或稍后重试 / 切换网络',
        textAlign: TextAlign.center,
        style: theme.textTheme.labelSmall
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
      if (step.reviewUrl.isNotEmpty) ...[
        Center(
          child: TextButton(
            onPressed: _busy ? null : () => _openVerify(step.reviewUrl),
            child: Text(
              '短信收不到？应用内验证',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.primary),
            ),
          ),
        ),
        Text(
          '应用内完成验证后，将自动重新登录',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    ];
  }

  List<Widget> _buildSmsLoginStep(ThemeData theme) => [
        TextField(
          controller: _mobileController,
          enabled: !_busy,
          keyboardType: TextInputType.phone,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: '手机号',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.phone_outlined),
          ),
        ),
        // 验证码输入框在发送成功后出现：没发短信就填不了，少一个「点了没反应」的困惑
        if (_smsSent) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _codeController,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: '短信验证码',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.shield_outlined),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: _busy ||
                      _codeController.text.trim().isEmpty ||
                      (_step?.smsCreditKey ?? '').isEmpty
                  ? null
                  : () => _loginWithSmsStep(
                        mobile: _mobileController.text,
                        code: _codeController.text,
                        creditKey: _step?.smsCreditKey ?? '',
                        smsToken: _step?.smsToken ?? '',
                      ),
              child: const Text('验证并登录'),
            ),
          ),
        ],
        const SizedBox(height: 8),
        _SmsSendButton(
          sent: _smsSent,
          sending: _sendingSms,
          cooldown: _cooldown,
          enabled: _mobileController.text.trim().isNotEmpty,
          onSend: () => _sendSms(_mobileController.text),
        ),
        Text(
          '短信需由你主动发送并填写验证码；未注册的手机号会按迅雷官方流程处理',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ];
}

/// 发送 / 重新发送验证码按钮（两条流程共用）：
/// 冷却期内显示剩余秒数并禁用，避免连点造成多条短信。
class _SmsSendButton extends StatelessWidget {
  const _SmsSendButton({
    required this.sent,
    required this.sending,
    required this.cooldown,
    required this.onSend,
    this.enabled = true,
  });

  final bool sent;
  final bool sending;
  final int cooldown;
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final label = cooldown > 0
        ? '$cooldown 秒后重新发送'
        : sent
            ? '重新发送验证码'
            : '发送验证码';
    final canClick = enabled && !sending && cooldown == 0;
    // 首次发送用主色按钮（引导），已发送后降级为次要按钮（避免误点）
    if (!sent) {
      return SizedBox(
        height: 48,
        child: FilledButton.tonal(
          onPressed: canClick ? onSend : null,
          child: sending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(label),
        ),
      );
    }
    return Center(
      child: TextButton(
        onPressed: canClick ? onSend : null,
        child: Text(label),
      ),
    );
  }
}
