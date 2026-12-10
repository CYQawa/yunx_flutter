/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../data/network/cookie_text.dart';
import '../../data/network/credential_text.dart';
import '../../data/system/open_url.dart';
import '../../ui/snackbar.dart';
import 'login_copy.dart';
import 'login_dialogs.dart';
import 'login_spec.dart';
import 'login_webview.dart';

/// 登录结果。
class LoginResult {
  const LoginResult({required this.credential, required this.nickname});

  final Map<String, String> credential;
  final String nickname;
}

/// 通用网页登录页。
///
/// 用户在网页里完成登录后，这里轮询采样本站凭证：形态完整且与上次不同 → 网络校验，
/// 通过即返回；页面登录过程中会短暂出现半截 Cookie，靠形态预检挡掉。
///
/// 与原版一致的三件套：进入页面弹登录教程、右上角「粘贴」手动输入、右上角「保存」兜底。
/// 把 WebView 返回值规整为裸字符串。
///
/// 123 的 authorToken 在 localStorage 中本身就带一对引号，经过
/// `encodeURIComponent` 后会变成 `%22...%22`；如果先剥引号再解码，
/// 最终仍会把引号带进 Bearer Token，所以顺序必须是先解码再去引号。
String decodeWebLoginValue(Object? raw) {
  final text = raw?.toString().trim() ?? '';
  if (text.isEmpty || text == '""' || text == 'null') return '';
  String decoded;
  try {
    decoded = Uri.decodeComponent(text);
  } catch (_) {
    decoded = text;
  }
  return normalizeCredentialValue(decoded);
}

class WebLoginPage extends StatefulWidget {
  const WebLoginPage({super.key, required this.spec, this.webViewFactory});

  final LoginSpec spec;

  /// 测试注入；正式启动按平台创建 WebView2 / 官方 WebView。
  final LoginWebViewAdapter Function()? webViewFactory;

  @override
  State<WebLoginPage> createState() => _WebLoginPageState();
}

class _WebLoginPageState extends State<WebLoginPage> {
  static const _pollInterval = Duration(milliseconds: 1500);
  static const _validateThrottle = Duration(seconds: 5);
  static const _sameCredentialRetry = Duration(seconds: 10);

  late final LoginWebViewAdapter _web =
      widget.webViewFactory?.call() ?? createLoginWebViewAdapter();
  Timer? _timer;
  bool _webReady = false;
  bool _runtimeMissing = false;

  LoginCopy get copy => widget.spec.copy;

  String _lastValidated = '';
  DateTime? _lastValidateAt;
  String _lastFailedCredential = '';
  DateTime? _lastFailedAt;

  /// 保存 / 校验在途：期间禁用「保存」「粘贴」按钮，避免并发写库
  bool _saving = false;

  /// 校验成功后的待返回结果（手动保存路径由弹窗触发，需要暂存）
  LoginResult? _pendingResult;

  bool _finished = false;

  /// 教程 / 风控 / 粘贴弹窗打开中：暂停自动检测，避免弹窗还开着页面就被自动登录关掉
  bool _dialogOpen = false;

  /// 页面加载进度 0..1；null 表示加载中但无法给出确定进度（WebView2）。
  double? _progress = 0;
  String? _loadError;

  LoginSpec get spec => widget.spec;

  @override
  void initState() {
    super.initState();
    _web
      ..onProgress = _handleProgress
      ..onError = _handleLoadError
      ..onPageFinished = () => unawaited(_applyZoomFix());
    unawaited(_boot());
    WidgetsBinding.instance.addPostFrameCallback((_) => _showIntroDialogs());
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_web.dispose());
    super.dispose();
  }

  /// 初始化平台 WebView（Windows 需要 WebView2 Runtime），再清会话并加载登录页。
  Future<void> _boot() async {
    try {
      await _web.initialize();
      await _web.setUserAgent(spec.userAgent);
      if (!mounted) return;
      setState(() => _webReady = true);
      await _web.prepareLogin(Uri.parse(spec.loginUrl));
      if (!mounted) return;
      _startPolling();
    } on LoginWebViewUnavailable catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.message;
        _runtimeMissing = error.runtimeMissing;
      });
    } on LoginWebViewException catch (error) {
      if (!mounted) return;
      setState(() => _loadError = error.message);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = '网页加载失败：$error');
    }
  }

  void _startPolling() {
    _timer ??= Timer.periodic(_pollInterval, (_) => _poll());
  }

  void _handleProgress(double? value) {
    if (!mounted) return;
    setState(() {
      _progress = value;
      if (value == 1) _loadError = null;
    });
  }

  void _handleLoadError(String message) {
    if (!mounted) return;
    setState(() => _loadError = message);
  }

  /// 进入页面先弹风控提示（百度），确认后再弹登录教程（避免两个弹窗叠层）。
  Future<void> _showIntroDialogs() async {
    if (!mounted) return;
    _dialogOpen = true;
    try {
      final risk = copy.riskNotice;
      if (risk != null) {
        final acknowledged = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => RiskNoticeDialog(notice: risk),
        );
        if (acknowledged != true || !mounted) return;
      }
      await showDialog<void>(
        context: context,
        builder: (_) =>
            LoginTutorialDialog(copy: copy, platformName: spec.displayName),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  /// 打开双指缩放的兜底：
  /// webview_flutter 没有暴露 useWideViewPort / builtInZoomControls 等设置，
  /// 只能在页面侧把站点的 viewport 限制放宽（部分站点用 touch-action 拦截手势，仍可能无效）。
  Future<void> _applyZoomFix() async {
    try {
      await _web.runJavaScript(_zoomFixScript);
    } catch (_) {
      // 注入失败不影响登录流程
    }
  }

  String get _zoomFixScript {
    final width = spec.loginViewportWidth;
    if (width != null) {
      return '''
(function () {
  try {
    var m = document.querySelector('meta[name=viewport]');
    if (!m) {
      m = document.createElement('meta');
      m.setAttribute('name', 'viewport');
      document.head.appendChild(m);
    }
    m.setAttribute('content', 'width=$width, initial-scale=0.3, maximum-scale=5, user-scalable=yes');
    var style = document.createElement('style');
    style.textContent = 'html, body { min-width: ${width}px !important; overflow-x: auto !important; touch-action: auto !important; }';
    document.head.appendChild(style);
  } catch (e) {}
})();
''';
    }
    return '''
(function () {
  try {
    var m = document.querySelector('meta[name=viewport]');
    if (!m) {
      m = document.createElement('meta');
      m.setAttribute('name', 'viewport');
      document.head.appendChild(m);
    }
    m.setAttribute('content', 'width=device-width, initial-scale=1, maximum-scale=5, user-scalable=yes');
    var style = document.createElement('style');
    style.textContent = 'html, body { touch-action: auto !important; }';
    document.head.appendChild(style);
  } catch (e) {}
})();
''';
  }

  Future<Map<String, String>?> _sample() async {
    if (spec.source == CredentialSource.cookie) {
      final cookie = await _web.readCookieHeader(spec.loginUrl);
      if (cookie.isEmpty) return null;
      return {'cookie': cookie};
    }

    final script = spec.sampleScript;
    if (script != null) {
      final raw = await _web.runJavaScriptResult(script);
      final decoded = _decodeJsValue(raw);
      if (decoded.isEmpty) return null;
      final parsed =
          spec.parseSample?.call(decoded) ?? const <String, String>{};
      return parsed.isEmpty ? null : parsed;
    }

    final key = spec.storageKey ?? '';
    final source = key.endsWith('_')
        ? "(function(){for(var i=0;i<localStorage.length;i++){"
              "var k=localStorage.key(i);if(k&&k.indexOf('$key')===0)"
              "return encodeURIComponent(localStorage.getItem(k));}return '';})()"
        : "encodeURIComponent(localStorage.getItem('$key')||'')";
    final raw = await _web.runJavaScriptResult(source);
    final decoded = _decodeJsValue(raw);
    if (decoded.isEmpty) return null;
    return {'accessToken': decoded};
  }

  String _decodeJsValue(Object? raw) => decodeWebLoginValue(raw);

  /// 网络校验：成功返回昵称，失败 null。（没有校验接口的平台只做形态校验，视为已登录）
  Future<String?> _nicknameFor(Map<String, String> credential) async {
    final validate = spec.validate;
    if (validate == null) return '已登录';
    try {
      return await validate(credential);
    } catch (_) {
      return null;
    }
  }

  /// 把粘贴文本转成凭证（视频平台先做 Cookie 形态整理）
  Map<String, String>? _credentialFromText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parse = spec.parseSample;
    if (parse != null) {
      final parsed = parse(trimmed);
      return parsed.isEmpty ? null : parsed;
    }
    final text = copy.normalizePastedCookie
        ? normalizePastedCookie(trimmed)
        : trimmed;
    final credential = spec.source == CredentialSource.cookie
        ? <String, String>{'cookie': text}
        : <String, String>{'accessToken': normalizeCredentialValue(text)};
    return spec.isPlausible(credential) ? credential : null;
  }

  /// 自动检测：轮询网页凭证，形态完整且与上次失败值不同 → 节流后网络校验。
  Future<void> _poll() async {
    if (_finished || _saving || _dialogOpen) return;
    try {
      final credential = await _sample();
      if (credential == null || !spec.isPlausible(credential)) return;

      final signature = jsonEncode(credential);
      if (signature == _lastValidated) return;

      final now = DateTime.now();
      final lastFailed = _lastFailedAt;
      if (signature == _lastFailedCredential &&
          lastFailed != null &&
          now.difference(lastFailed) < _sameCredentialRetry) {
        return;
      }
      final last = _lastValidateAt;
      if (last != null && now.difference(last) < _validateThrottle) return;

      _lastValidateAt = now;
      _finished = true;
      setState(() => _saving = true);

      final nickname = await _nicknameFor(credential);
      if (!mounted) return;

      if (nickname == null) {
        // 中间态/凭证无效：记下原文继续轮询
        _lastValidated = signature;
        _lastFailedCredential = signature;
        _lastFailedAt = DateTime.now();
        _finished = false;
        setState(() => _saving = false);
        return;
      }

      setState(() => _saving = false);
      showYunxSnackBar(context, '登录成功');
      if (mounted) {
        Navigator.of(context)
            .pop(LoginResult(credential: credential, nickname: nickname));
      }
    } catch (_) {
      // 采样失败按「还没登录好」处理，继续轮询
      if (mounted) setState(() => _saving = false);
      _finished = false;
    }
  }

  /// 右上角「保存」：手动提取一次网页凭证（自动检测失败时的兜底）。
  Future<void> _manualSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final credential = await _sample();
      if (!mounted) return;
      if (credential == null || !spec.isPlausible(credential)) {
        showYunxSnackBar(context, copy.noLoginState);
        return;
      }
      final nickname = await _nicknameFor(credential);
      if (!mounted) return;
      if (nickname == null) {
        showYunxSnackBar(context, copy.noLoginState);
        return;
      }
      showYunxSnackBar(context, '登录成功');
      if (mounted) {
        Navigator.of(context)
            .pop(LoginResult(credential: credential, nickname: nickname));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 右上角「粘贴」：手动输入 Cookie / Token / 凭据。
  Future<void> _openPasteDialog() async {
    if (_saving) return;
    _pendingResult = null;
    _dialogOpen = true;
    final bool? saved;
    try {
      saved = await showDialog<bool>(
        context: context,
        builder: (_) => PasteCredentialDialog(copy: copy, onSave: _savePasted),
      );
    } finally {
      _dialogOpen = false;
    }
    if (saved != true || !mounted) return;
    showYunxSnackBar(context, '登录成功');
    Navigator.of(context).pop(_pendingResult);
  }

  Future<bool> _savePasted(String raw) async {
    final credential = _credentialFromText(raw);
    if (credential == null) {
      if (mounted) showYunxSnackBar(context, copy.invalidMessage);
      return false;
    }
    final nickname = await _nicknameFor(credential);
    if (nickname == null) {
      if (mounted) showYunxSnackBar(context, copy.invalidMessage);
      return false;
    }
    _pendingResult = LoginResult(credential: credential, nickname: nickname);
    return true;
  }

  void _reload() {
    setState(() {
      _loadError = null;
      _progress = 0;
    });
    unawaited(_web.reload());
    _startPolling();
  }

  Future<void> _openWebView2Download() async {
    await openExternalUrl(
      'https://developer.microsoft.com/microsoft-edge/webview2/',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(spec.title),
        actions: [
          if (copy.showRefresh)
            IconButton(
              tooltip: '刷新网页',
              onPressed: _saving ? null : _reload,
              icon: const Icon(Icons.refresh),
            ),
          IconButton(
            tooltip: copy.manualTitle,
            onPressed: _saving ? null : _openPasteDialog,
            icon: const Icon(Icons.content_paste_outlined),
          ),
          TextButton(
            onPressed: _saving ? null : _manualSave,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('保存'),
          ),
        ],
      ),
      body: Column(
        children: [
          // 页面加载进度：WebView2 没有百分比时显示不确定进度。
          if (_progress != 1 && _loadError == null)
            LinearProgressIndicator(value: _progress, minHeight: 2),
          Expanded(
            child: Stack(
              children: [
                if (_webReady) _web.build(context),
                if (_loadError != null)
                  _LoadErrorView(
                    message: _loadError!,
                    runtimeMissing: _runtimeMissing,
                    onInstallRuntime: _runtimeMissing
                        ? () => unawaited(_openWebView2Download())
                        : null,
                    onManualLogin: _saving ? null : _openPasteDialog,
                    onRetry: _webReady ? _reload : () => unawaited(_boot()),
                  )
                else if (!_webReady ||
                    (_progress != null && _progress! <= 0.05))
                  ColoredBox(
                    color: theme.colorScheme.surface,
                    child: const Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadErrorView extends StatelessWidget {
  const _LoadErrorView({
    required this.message,
    required this.onRetry,
    this.runtimeMissing = false,
    this.onInstallRuntime,
    this.onManualLogin,
  });

  final String message;
  final VoidCallback onRetry;
  final bool runtimeMissing;
  final VoidCallback? onInstallRuntime;
  final VoidCallback? onManualLogin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                runtimeMissing ? Icons.web_asset_off : Icons.cloud_off,
                size: 48,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text('网页加载失败', style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                runtimeMissing
                    ? '安装 WebView2 Runtime 后即可在应用内登录；也可以直接改用 Cookie / Token 登录。'
                    : '若这个平台在本地访问不了（例如被墙的境外站点），请先连上代理再重试',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (onInstallRuntime != null)
                    FilledButton.icon(
                      onPressed: onInstallRuntime,
                      icon: const Icon(Icons.download, size: 18),
                      label: const Text('下载 WebView2'),
                    ),
                  if (onManualLogin != null)
                    OutlinedButton.icon(
                      onPressed: onManualLogin,
                      icon: const Icon(Icons.content_paste, size: 18),
                      label: const Text('手动粘贴凭证'),
                    ),
                  FilledButton.tonal(
                    onPressed: onRetry,
                    child: const Text('重试'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
