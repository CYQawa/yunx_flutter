<div align="center">

# 云析 · YunX（Flutter 版）

**网盘分享链接解析与高速下载 —— Flutter 重写**

![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter)
![Platform](https://img.shields.io/badge/platform-Android-3DDC84)
![License](https://img.shields.io/badge/license-AGPL--3.0-blue)

</div>

***

## 这是什么

本仓库是 [云析 YunX](https://github.com/CYQawa/YunX) Android 版（Kotlin / Jetpack Compose）的 **Flutter 重写工程**。

> **状态：迁移进行中。** 当前只完成了工程骨架，界面是一张进度看板，业务功能尚未接入。

下载引擎将统一使用 [Gopeed](https://github.com/GopeedLab/gopeed) 内核。

## 平台

| 平台 | 状态 |
|---|---|
| Android | 迁移目标 |
| Windows | 保留脚手架，暂未启用 |

## 构建

```bash
flutter pub get
flutter build apk --release
```

产物为 `build/app/outputs/flutter-apk/app-release.apk`，**未签名**，安装前需要自行签名：

```bash
apksigner sign --ks your-release.jks \
  --ks-key-alias <alias> \
  --ks-pass pass:<密钥库口令> --key-pass pass:<密钥口令> \
  --out yunx-signed.apk app-release.apk
```

## 本地开发

```bash
flutter run -d android
flutter analyze
flutter test
```

## 包名与版本

| 项 | 值 | 说明 |
|---|---|---|
| applicationId | `com.yunx.app` | 与 Android 版一致，用同一证书签名后可覆盖升级 |
| versionName / Code | `1.3.1` / `15` | 与 Android 版对齐（见 `pubspec.yaml`） |
| minSdk / targetSdk | 24 / 34 | 与 Android 版一致 |
| 主分支 | `flutter` | `master` 留给 Android 版 |

## 目录结构

```
lib/
├── main.dart                入口
├── app/
│   ├── app.dart             根 Widget + 首页
│   └── theme/app_theme.dart MD3 主题
└── core/
    └── constants.dart       应用信息 + 迁移进度
android/                     Android 工程
windows/                     Windows 工程（暂未启用）
```

## 开源协议

本项目沿用上游 **GNU AGPL-3.0** 协议，版权归 **CYQawa** 所有，详见 [LICENSE](LICENSE)。

如果你使用了本项目的代码，请同样以 AGPL-3.0 开放源代码。

> 云析永远免费开源。如果你是在任何地方"花钱买到"的，说明你被骗了，请立即退款。

### 第三方组件

- **[Gopeed](https://github.com/GopeedLab/gopeed)** —— 下载内核，GPL-3.0。
  本应用以独立内核形式集成，其源代码与许可证见上游仓库；分发时须一并提供获取方式。
