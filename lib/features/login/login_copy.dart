/*
 * YunX (云析) - A network drive share-link parser and high-speed downloader.
 * Copyright (C) 2026 CYQawa
 *
 * 本文件以 GNU Affero General Public License v3.0 或更新版本授权。
 * 详见项目根目录 LICENSE。
 */

import '../../data/network/xunlei_web_credential.dart';

/// 登录页文案与弹窗配置。
///
/// 文案逐字取自 Android 版 `res/values/strings_login.xml`，不做改写；
/// 每个平台的教程行数、手动入口标题、粘贴提示、无效提示都按原版分别列出。
class LoginCopy {
  const LoginCopy({
    this.tutorialTitle = '登录教程',
    this.tutorialLines = const [],
    this.manualTitle = '手动输入 Cookie',
    this.pasteHint = '粘贴 Cookie…',
    this.credentialHint,
    this.invalidMessage = 'Cookie 无效或已过期，请重新复制',
    this.riskNotice,
    this.manualOnly = false,
    this.normalizePastedCookie = false,
    this.showRefresh = false,
    this.credentialLabel = 'Cookie',
    this.noLoginState = '未检测到登录态，请先完成登录',
    this.manualOnlyReason,
    this.cookieHowto,
  });

  /// 「登录教程」/「登录说明」/「网页登录说明」——三种标题在原版里分别用在不同页面
  final String tutorialTitle;

  /// 教程正文；`%1$s` 会替换成平台名
  final List<String> tutorialLines;

  final String manualTitle;
  final String pasteHint;

  /// 手动输入弹窗里输入框上方的说明
  final String? credentialHint;

  /// 保存失败（形态不完整 / 校验不过）时的提示
  final String invalidMessage;

  /// 百度风控提示：进页面先弹，勾选后才能继续
  final RiskNotice? riskNotice;

  /// 原版不提供网页登录（Pixiv 风控不允许内置网页登录），直接进入粘贴页
  final bool manualOnly;

  /// 视频平台专有：粘贴内容支持 JSON / Cookie: 前缀等形态
  final bool normalizePastedCookie;

  /// 视频登录页右上角有「刷新网页」入口
  final bool showRefresh;

  /// 账号弹窗里的凭据标签（Cookie / Token / appToken）
  final String credentialLabel;

  final String noLoginState;

  /// Pixiv 专用：「为什么没有网页登录」说明
  final String? manualOnlyReason;

  /// Pixiv 专用：获取方法说明
  final String? cookieHowto;

  String lineAt(int index, String platformName) {
    final line = tutorialLines[index];
    return line.replaceAll('%1\$s', platformName);
  }

  String formatReason(String platformName) =>
      (manualOnlyReason ?? '').replaceAll('%1\$s', platformName);

  String formatHowto(String platformName) =>
      (cookieHowto ?? '').replaceAll('%1\$s', platformName);
}

/// 百度「使用前请阅读」风控提示。
class RiskNotice {
  const RiskNotice({
    required this.title,
    required this.lead,
    required this.detail,
    required this.footnote,
    required this.ackLabel,
    this.confirmLabel = '继续',
  });

  final String title;
  final String lead;
  final String detail;
  final String footnote;
  final String ackLabel;
  final String confirmLabel;
}

const RiskNotice baiduRiskNotice = RiskNotice(
  title: '使用前请阅读',
  lead: '百度网盘风控严重，可能导致你的账号被风控。',
  detail: '以下情况通常都是风控导致，不是软件故障：\n· 获取 bdstoken 失败\n· 个人网盘文件列表加载不出来',
  footnote: '请勿高频操作（频繁解析/转存/下载/上传），如遇异常建议降低使用频率或稍后再试。',
  ackLabel: '我已阅读并了解上述风险',
);

/// 夸克
const LoginCopy quarkLoginCopy = LoginCopy(
  tutorialLines: [
    '1. 在下方网页中登录夸克账号',
    '2. 登录完成后将自动检测登录；若未自动登录，点右上角「保存」',
    '3. 或点击「粘贴」图标，手动输入 Cookie（需含 __pus= 与 __puus=）',
    '4. Cookie 约 30 天有效，失效后需重新登录',
  ],
  credentialHint: '从网页登录态复制完整的 Cookie（需包含 __pus= 与 __puus=）',
  invalidMessage: 'Cookie 无效，请检查是否包含 __pus= 与 __puus=',
);

/// UC
const LoginCopy ucLoginCopy = LoginCopy(
  tutorialLines: [
    '1. 在下方网页中登录 UC 账号',
    '2. 登录完成后将自动检测登录；若未自动登录，点右上角「保存」',
    '3. 或点击「粘贴」图标，手动输入 Cookie（需含 __pus= 与 __puus=）',
    '4. Cookie 有效期有限，失效后需重新登录',
  ],
  credentialHint: '从网页登录态复制完整的 Cookie（需包含 __pus= 与 __puus=）',
  invalidMessage: 'Cookie 无效，请检查是否包含 __pus= 与 __puus=',
);

/// 百度
const LoginCopy baiduLoginCopy = LoginCopy(
  tutorialLines: [
    '1. 在下方网页中登录百度账号',
    '2. 登录完成后将自动检测登录；若未自动登录，点右上角「保存」',
    '3. 或点击「粘贴」图标，手动输入 Cookie（需含 BDUSS=）',
    '4. Cookie 长期有效，失效后需重新登录',
  ],
  credentialHint: '从网页登录态复制完整的 Cookie（需包含 BDUSS=）',
  invalidMessage: 'Cookie 无效，请检查是否包含 BDUSS=',
  riskNotice: baiduRiskNotice,
);

/// 139
const LoginCopy c139LoginCopy = LoginCopy(
  tutorialLines: [
    '1. 在下方网页中登录 139 网盘账号（手机号）',
    '2. 登录完成后将自动检测登录；若未自动登录，点右上角「保存」',
    '3. 或点击「粘贴」图标，手动输入 Cookie（需含 Os_SSo_Sid= 与 RMKEY=）',
    '4. 若网页空白：用系统浏览器打开 yun.139.com 登录后复制 Cookie 粘贴，效果相同',
    '5. Cookie 有效期有限，失效后需重新登录',
  ],
  credentialHint: '从网页登录态复制完整的 Cookie（需包含 Os_SSo_Sid= 与 RMKEY=）',
  invalidMessage: 'Cookie 无效，请检查是否包含 Os_SSo_Sid= 与 RMKEY=',
);

/// 115
const LoginCopy pan115LoginCopy = LoginCopy(
  tutorialLines: [
    '1. 在下方网页中登录 115 账号（支持扫码 / 短信 / 账号密码）',
    '2. 登录完成后将自动检测并登录，无需手动操作',
    '3. 若自动登录未触发，可点右上角「保存」手动提取（读取网页 Cookie）',
    '4. 或点击「粘贴」图标，手动粘贴整串 Cookie',
    '5. 115 的 Cookie 会定期轮换，失效后重新登录即可',
  ],
  credentialHint: '登录 115 网页版后，复制浏览器中的 Cookie 粘贴到这里（需包含 UID 与 SEID）',
  invalidMessage: 'Cookie 无效或已过期，请检查是否包含 UID 与 SEID',
);

/// 123
const LoginCopy pan123LoginCopy = LoginCopy(
  tutorialLines: [
    '1. 在下方网页中登录 123 云盘账号（支持账号密码 / 短信验证码）',
    '2. 登录完成后将自动检测并登录，无需手动操作',
    '3. 若自动登录未触发，可点右上角「保存」手动提取（读取网页 localStorage 的 authorToken）',
    '4. 或点击「粘贴」图标，手动粘贴 Token',
    '5. Token 长期有效，失效后需重新登录',
  ],
  manualTitle: '手动输入 Token',
  pasteHint: '粘贴 authorToken…',
  credentialHint: '登录 123 云盘网页后，复制其 localStorage 中的 authorToken 值粘贴到这里（可用浏览器开发者工具查看）',
  invalidMessage: 'Token 无效，请检查是否为完整的 authorToken',
  credentialLabel: 'Token',
);

/// 迅雷网页登录
const LoginCopy xunleiWebLoginCopy = LoginCopy(
  tutorialTitle: '网页登录说明',
  tutorialLines: [
    '1. 在下方网页中登录迅雷账号（手机号验证码 / 扫码 / 密码都行）',
    '2. 登录完成后会自动识别并登录，通常无需手动操作',
    '3. 若没自动登录，可点右上角「保存」手动提取一次',
    '4. 仍不行就点「粘贴」图标，把网页登录后的凭据 JSON 贴进来',
    '5. 网页登录的令牌可自动续期；失效后需重新登录',
  ],
  manualTitle: '手动粘贴登录凭据',
  pasteHint: '粘贴凭据 JSON…',
  credentialHint:
      '在电脑浏览器登录 pan.xunlei.com 后，从开发者工具复制 localStorage 中 '
      '${XunleiWebCredential.storageKey} 的值（整段 JSON 即可）',
  invalidMessage: '凭据无效或已过期，请确认复制的是完整内容',
  noLoginState: '未检测到登录态，请先在网页中完成登录',
  credentialLabel: 'Token',
);

/// 视频平台（哔哩哔哩 / 抖音 / 小红书 / 快手 / 微博 / AcFun）
const LoginCopy videoLoginCopy = LoginCopy(
  tutorialLines: [
    '1. 在下方网页中登录%1\$s账号',
    '2. 登录成功后会自动检测并保存，无需手动操作',
    '3. 若没有自动保存，点右上角「保存」；也可点「粘贴」图标手动输入 Cookie',
    '4. Cookie 会加密保存在本机，失效后需重新登录',
  ],
  credentialHint: '从浏览器或抓包工具复制完整的 Cookie 后粘贴到这里',
  normalizePastedCookie: true,
  showRefresh: true,
);

/// Pixiv：原版不提供网页登录，只有粘贴
const LoginCopy pixivLoginCopy = LoginCopy(
  manualOnly: true,
  normalizePastedCookie: true,
  credentialHint: '从浏览器或抓包工具复制完整的 Cookie 后粘贴到这里',
  manualOnlyReason:
      '%1\$s 的登录页带有风控验证（reCAPTCHA），在 App 内置网页里无法完成登录，因此这里不再提供网页登录，改为直接粘贴 Cookie。',
  cookieHowto:
      '获取方法：在电脑浏览器登录 %1\$s 后打开开发者工具（F12）→ Application / 存储 → Cookies，复制该站点下的整条 Cookie。',
);

/// 光鸭云盘（只有账号密码 + 短信验证码，没有网页登录）
const LoginCopy guangyaLoginCopy = LoginCopy(
  tutorialTitle: '登录说明',
  credentialLabel: 'Token',
  tutorialLines: [
    '1. 输入光鸭云盘账号与密码后点击「登录」。',
    '2. 也可点「验证码登录」，用手机号接收短信验证码登录（新用户自动注册）。',
    '3. 登录成功后 access / refresh 令牌与设备标识会加密保存在本机。',
    '4. 若提示需要安全验证，请重试或改用其它登录方式。',
  ],
);

/// 蓝奏云优享版（只有账号密码）
const LoginCopy ilanzouLoginCopy = LoginCopy(
  tutorialTitle: '登录说明',
  tutorialLines: [
    '1. 输入蓝奏云优享版的用户名与密码后点击「登录」。',
    '2. 登录成功后 appToken 与设备标识会加密保存在本机。',
    '3. 若提示访问验证未通过，请稍后重试或使用网页登录。',
  ],
  credentialLabel: 'appToken',
);

/// 蓝奏云（只有账号密码）
const LoginCopy lanzouLoginCopy = LoginCopy(
  tutorialTitle: '登录说明',
  tutorialLines: [
    '1. 输入蓝奏云账号（用户名或手机号）与密码后点击「登录」。',
    '2. 登录成功后 Cookie 会加密保存在本机，用于个人盘与分享转存。',
    '3. 若提示密码错误，请核对后重试（连续失败请稍后再试）。',
  ],
);
