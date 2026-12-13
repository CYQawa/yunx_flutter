# AGENTS.md

本文件写给在本仓库中工作的编码 Agent：项目边界、工作方式、代码约定、验证要求和已知陷阱。动手前请先读完。

产品介绍、构建产物与自行签名说明见 [README.md](README.md)。

## 工作方式

- 动手前先读相关实现、测试和 Kotlin 原版对应代码；仓库已有同类实现时沿用它的模式，不要凭空设计接口。
- 行为、文案、字段、错误提示以 Kotlin 原版为准。原版没有参考实现时先明确说明，不要自创。
- 只改与当前任务相关的文件。不做无关重构、不批量格式化、不顺带升级依赖。
- 新增依赖前先确认现有依赖（dio、drift、ffi、webview_flutter、file_picker 等）确实做不到；新增时要给出理由。
- 每次改动后必须运行 `flutter analyze`（No issues found）和 `flutter test`（全绿）；涉及 UI 的补对应测试。
- 不在代码里留临时调试代码、注释掉的旧实现或无关 TODO。
- 安装、权限、前台服务等 Android 运行时行为无法在 `flutter test` 中覆盖；交付时明确标注需要真机验证，不要宣称已经验证过。

## 项目定位

- 云析 YunX 的 Flutter 重写版，业务行为对齐 Kotlin + Jetpack Compose 原版：<https://github.com/CYQawa/YunX>。
- 目标平台是 Android 与 Windows 桌面。Windows 使用独立桌面布局、原生文件选择与 Gopeed DLL，不要删除 `windows/runner/gopeed/` 下的运行库。
- Android 包名固定 `com.yunx.flutter`，`minSdk 24`、`targetSdk 34`。与 Kotlin 原版 `com.yunx.app` 不同，**不能覆盖升级原版**，但可与其并存；debug 变体带 `.debug` 后缀，调试时不要改包名。
- Windows 只发布 x64；网页登录使用 `webview_flutter_windows`（Microsoft Edge WebView2），要求 Windows 10 1809+。用户机器缺少 WebView2 Runtime 时登录页必须给出安装引导和手动凭证兜底。新增登录入口时必须判断 `AppPlatform.supportsWebView`。
- 版本号 `1.0.0-beta (1)` 同时写在 `pubspec.yaml`、`lib/core/constants.dart` 和 `android/app/build.gradle.kts` 的 `versionName`，`test/pages_test.dart` 会断言，升级时三处一起改；Android `versionName` 不能直接用 `flutter.versionName`，Flutter 会把预发布号 `1.0.0-beta` 解析成 `1.0`。
- 主要功能已经接入，仍有细节在与原版对齐；README 是面向用户的功能与构建说明，代码结构以本文件为准。

## 常用命令

```bash
flutter pub get
flutter analyze                 # 必须 No issues found
flutter test                    # 全量单元 / Widget 测试
flutter run -d <device>
flutter build apk --release     # 未配置签名证书时产物未签名
flutter build windows --release # Windows x64，产物在 build/windows/x64/runner/Release
```

修改 Drift 表后重新生成（`lib/data/db/app_database.g.dart` 是生成文件，不要手改）：

```bash
dart run build_runner build --delete-conflicting-outputs
```

应用图标由脚本生成并入库，平时不需要重跑：

```bash
dart run tool/gen_icons.dart
```

## 目录与分层

| 路径 | 内容 |
|---|---|
| `lib/app/` | 根 Widget、桌面侧栏/移动底栏、顶栏、MD3 主题（配色、圆角、排版） |
| `lib/core/` | 全局常量（`AppInfo`）与平台判断（`AppPlatform`） |
| `lib/data/auth/` | 多账号、书签、旧版数据库迁移、迅雷 token 续期 |
| `lib/data/cloud/` | `DriveProvider` 抽象、各网盘实现、`drive_providers.dart` 注册表 |
| `lib/data/network/` | 各平台 HTTP 接口、Cookie / 凭证解析、分享链接解析 |
| `lib/data/download/` | 下载任务模型与仓库、Gopeed 客户端、HLS、保存 / 打开 / 安装 APK |
| `lib/data/upload/` | 上传编排（`UploadRunner`）、上传 IO 与模型 |
| `lib/data/db/` | Drift 表定义、迁移、生成码 |
| `lib/data/{settings,system,announcement,backup,history,log}/` | 设置、系统能力、公告、账号备份、解析历史、日志；`system/deep_links.dart` 与 `system/link_open.dart` 是 Android 链接唤起桥；`backup/auth_backup_crypto.dart` 是跨平台备份加密 |
| `lib/features/` | 按页面拆分，页面与自己的 controller 同目录；`login/login_webview.dart` 是 Android/iOS 与 Windows WebView2 的登录适配层；`player/` 是 media_kit 在线播放器 |
| `lib/ui/` | 跨页面复用组件（文件列表、进度、转场、格式化等） |
| `test/` | 与 `lib/` 对应的单元测试与 Widget 测试 |
| `android/app/src/main/kotlin/com/yunx/flutter/` | Kotlin 原生桥、深链接/链接唤起、前台下载服务、崩溃页 |
| `windows/runner/` | Windows 窗口、最小尺寸、Gopeed DLL 复制 |
| `tool/gen_icons.dart` | 应用图标生成脚本 |

分层约定：

- 依赖方向单向：`features/`、`ui/` → `data/`；`data/` 不 import `features/`。页面不直接拼 HTTP，网盘能力统一走 `DriveProvider`，下载统一走 `DownloadController`。
- 状态管理：页面内部临时状态用 `StatefulWidget` + `setState`；跨页面共享用 `ChangeNotifier` + `InheritedNotifier` scope（`DownloadScope`、`AppSettingsScope`）+ `AnimatedBuilder`。不要引入 bloc / provider / riverpod 等。
- Material 组件统一从 `package:material_ui/material_ui.dart` 导入（Flutter 3.50 起 Material 已从 framework 拆成这个包）。只有与仍依赖 `flutter/material.dart` 的第三方库（如 `flutter_markdown`）互操作时才 `import 'package:flutter/material.dart' as flutter;`，并注释说明原因，做法见 `lib/features/announcements/announcement_detail_page.dart`。
- UI 文案、注释一律中文；没有 intl，字符串直接写在页面里。
- 新增 Dart 文件沿用现有 AGPL-3.0 文件头（参考任意 `lib/` 文件；`*.g.dart` 生成文件除外）。
- 日志统一用 `AppLog.instance.info/warning/error`，不要 `print`；后台异常也要兜住并记录。
- 颜色、圆角、字号从 `Theme.of(context)`（`colorScheme`、`AppShapes` 扩展）取，不要硬编码。
- 平台通道调用失败要降级而不是崩溃（参考 `DownloadForeground` 的静默降级）。
- 平台差异用 `AppPlatform`（基于 `defaultTargetPlatform`）判断，便于 Widget 测试通过 `debugDefaultTargetPlatformOverride` 覆盖；文件落盘等必须依赖真实系统的代码再用 `dart:io Platform`。

## 数据与设置

- Drift 数据库是私有目录下的 `yunx_flutter.db`，当前 `schemaVersion = 4`。改表必须 `schemaVersion + 1` 并在 `onUpgrade` 补迁移，再跑 build_runner；否则老用户升级会崩。
- 旧版 Kotlin / Room 数据库 `<app>/databases/yunx.db` 由 `LegacyMigrator` 以只读方式一次性导入（标记 `legacy_imported`），不要改写或删除旧库。
- 账号凭证格式必须与 Kotlin 版一致（明文 JSON 存应用私有目录），改格式会导致旧账号读不出来。
- 设置项的 key、默认值和读写集中在 `AppSettings`；新增设置要同时处理默认值、落库、页面绑定与测试。

## 原生桥

Dart 通过 MethodChannel 调 Kotlin，通道名和两侧方法必须同步修改：

| 通道 | 用途 | Dart 侧 |
|---|---|---|
| `yunx/system` | 打开链接、系统强调色、切换图标、测试崩溃 | `data/system/open_url.dart`、`data/settings/app_settings.dart`、`features/settings/theme_page.dart` |
| `yunx/permissions` | 存储 / 通知 / 电池优化状态与请求 | `data/system/permissions_client.dart` |
| `yunx/download_storage` | 保存文件、选目录、删除、打开、安装 APK | `data/download/download_storage.dart`（Windows 走 Dart 文件系统分支） |
| `yunx/download_service` | 前台下载服务 start / update / stop | `data/download/download_foreground.dart` |
| `yunx/gopeed` | Gopeed 内核启停、任务创建与状态 | `data/download/gopeed_engine.dart` |
| `yunx/webview_cookie` | 网页登录读取 / 清理 Cookie | `features/login/web_login_page.dart` |
| `yunx/legacy_crypto` | 解密旧版加密数据 | `data/auth/legacy_migrator.dart` |
| `yunx/auth_backup` | Android 保存到 Download / 选择备份文件 | `data/backup/auth_backup_service.dart`、`auth_backup_file_store.dart`；加解密已迁移到 Dart |
| `yunx/deep_links` | 启动 intent / onNewIntent 的链接文本交给 Flutter | `data/system/deep_links.dart` |
| `yunx/link_open` | 链接唤起各 activity-alias 的启停与系统设置入口 | `data/system/link_open.dart`、`features/settings/link_open_page.dart` |

Kotlin 侧的处理集中在 `MainActivity.kt`，前台服务在 `DownloadForegroundService.kt`。
Gopeed 内核是 vendored 的 `android/app/libs/libgopeed.aar`（GPL-3.0），未确认前不要替换或删除。

## 新增或调整一个网盘

1. `data/network/`：接口请求、响应字段解析、凭证校验。
2. `data/cloud/xxx_drive_provider.dart`：实现 `DriveProvider`，在 `data/cloud/drive_providers.dart` 注册；UI 只依赖这个接口。
3. `data/network/share_platform.dart` + `share_link_parser.dart`：分享链接识别与提取码。
4. `features/login/login_registry.dart` + `login_spec.dart`：登录方式（Cookie / 网页 / token）与账号校验。
5. 上传、转存、建分享等能力在 provider 里实现，按需打开 `supportsUpload` / `supportsShareSave` / `supportsShareCreate`。
6. 补测试：请求构造、响应解析、分享解析、能力开关。

## 容易踩的坑

- **下载文件位置有多种形态**：Android 10+ 是 MediaStore 的 `content://`；Android 9 及以下是 `file://` 或绝对路径；Windows 是普通绝对路径。打开、删除、安装都必须兼容，不要只处理其中一种。
- **Windows 保存逻辑在 Dart 侧**：`DownloadStorage(desktopOverride: true)` 会把文件复制到用户选择的目录，自动创建子目录并避开重名；UI 测试可用该参数覆盖平台，不需要真实 Windows 文件选择器。
- **认证备份加密不能只改一端**：文件格式是 `Base64(magic + salt + iv + AES-GCM ciphertext/tag)`，PBKDF2-HMAC-SHA256 210000 次（V1 10000 次）。修改参数必须同时保留旧文件解密测试，否则 Android/Windows 互导会失败。
- **Windows 登录页与视频隐藏 WebView 是两套能力**：`AppPlatform.supportsWebView` 控制网页登录；`videoWebViewAvailable` 仍只允许 Android，不要因为 Windows 登录可用就把抖音隐藏 WebView 打开。
- **播放器请求头必须与下载一致**：`data/download/download_headers.dart` 的 `buildDownloadHeaders` 同时服务下载和预览；不要在新预览入口里只传 `Cookie`。带 `Referer` / `Cookie` / UA 的直链少一个头就是 403/黑屏。
- **HLS 不一定带 `.m3u8` 后缀**：`MediaPlaybackSource.isHls` 为真时需要给 `NativePlayer` 设置 `demuxer-lavf-format=hls`；只靠 URL 后缀会漏掉 UC 等平台的转码流。
- **播放器控制层不要 import `flutter/material.dart`**：应用主题由 `material_ui` 提供，media_kit 自带 Material 控件会拿不到主题。`features/player/player_chrome.dart` 使用 `material_ui`，并套透明 `Material` 以便全屏路由里的 Ink 正常工作。
- **退出播放器全屏要恢复 edge-to-edge**：media_kit 默认的 `onExitFullscreen` 会切到 `SystemUiMode.manual`，必须在 `MediaKitPlaybackController` 的自定义退出回调里恢复 `SystemUiMode.edgeToEdge`，否则之前修好的状态栏问题会复发。
- **media_kit 依赖是临时固定 fork**：pub.dev 1.2.6 未适配 Flutter 3.50，且 release 存在 `Player.dispose` 崩溃；`pubspec.yaml` 的 `dependency_overrides` 固定到包含上游 #1435/#1490 的 commit。上游正式发版后应删除 override，不要随手升级。
- **安装 APK 必须拿到真实文件路径**：`file://` 传给 FileProvider 前要先 `Uri.parse(uri).path`；直接把 `File('file://...')` 交给 FileProvider 会抛 `Failed to find configured root`，安装器拉不起来（修复在 `MainActivity.installDownloadedApk`）。安装还需要 `REQUEST_INSTALL_PACKAGES` 与系统「安装未知应用」授权；原生返回 `ok / permission_required / not_found`，Dart 映射为 `ApkInstallResult`。
- **明文 HTTP 需要白名单**：`android/app/src/main/res/xml/network_security_config.xml` 只放行了公告服务和本机回环地址；新接口用 HTTP 必须加域，正式接口应走 HTTPS。
- **下载主流程是 Gopeed**（`GopeedEngine` + 原生 AAR）。`data/download/download_engine.dart`、`hls_downloader.dart` 是纯 Dart 的早期实现，目前只被测试引用，改下载行为不要改错地方。
- **原生异常没有控制台**：安装、权限类问题把诊断写进应用私有目录 `logs/`（安装流程写 `install.log`），「运行日志」页会一起读取。
- **测试不要发真实网络请求**：Dio 注入 fake；MethodChannel 用 `TestDefaultBinaryMessengerBinding` mock；数据库用 `AppDatabase.memory()`。
- 签名证书与口令不应入库，`.gitignore` 已忽略 `*.jks`、`*.keystore`、`key.properties`。
- **Android 发布包只出 arm64**：`.github/workflows/build.yml` 用 `-Ptarget-platform=android-arm64 -PyunxArm64Only=true`，同时依赖 `android/app/build.gradle.kts` 的 `useLegacyPackaging = true`。去掉后会把 armeabi-v7a/x86_64 和插件 so 一起打进来，包体从约 40 MB 涨到约 77 MB。CI 签名依赖 `KEYSTORE_BASE64`、`KEYSTORE_PASSWORD`、`KEY_ALIAS`、`KEY_PASSWORD` 四个 Secrets；`KEY_ALIAS` 必须与 JKS 中实际大小写一致，任何签名材料都不要打印、提交或写入摘要。
- `flutter analyze` 的 `analyzer.exclude` 排除了 `build/`、`android/`、`windows/`，但 `test/` 会被检查。

## 测试

- 逻辑改动配套 `test/` 下测试，文件名 `*_test.dart`，用例描述用中文写清行为。
- Widget 测试直接 pump 具体页面，通过构造函数注入 fake（如 `test/onboarding_test.dart` 里的 `_FakePermissions`），不要依赖真实 `main()`。
- 依赖 Android 运行时的行为（安装、权限、前台服务、深链接 intent）无法在 `flutter test` 里覆盖，需要真机验证；能抽成纯函数的部分尽量抽出来测。
- Windows UI 测试用 `debugDefaultTargetPlatformOverride = TargetPlatform.windows` 并注册 `addTearDown` 复位；不要依赖 Linux 测试环境的默认平台判断。
- 链接唤起的清单 alias 与 `MainActivity.linkOpenAliases`、Dart 的 `LinkOpenTarget.id` 三处必须同步；任何一处拼写不一致都会静默失效。

## 与原版对齐

- 行为、文案、错误提示、请求字段与签名算法以 Kotlin 原版为准，不要自创实现；原版没有的能力就不要假装支持。
- 第三方组件（Gopeed）是 GPL-3.0，media_kit 是 MIT；分发时保留各自上游获取方式与运行库许可证说明。
