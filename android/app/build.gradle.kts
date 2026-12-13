import java.io.File

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ---- 发布签名：沿用 Android 项目的同一套环境变量约定，便于用同一张证书签名 ----
// 四项变量齐备且证书文件真实存在才注册 release 签名，否则产出未签名包
// （与 Android 原项目的行为一致：本地/未配密钥时出 unsigned，由使用者自行签名）。
//   YUNX_KEYSTORE_FILE      证书文件路径
//   YUNX_KEYSTORE_PASSWORD  密钥库口令
//   YUNX_KEY_ALIAS          密钥别名
//   YUNX_KEY_PASSWORD       密钥口令
val yunxKeystorePath: String? = System.getenv("YUNX_KEYSTORE_FILE")?.takeIf { it.isNotBlank() }
val releaseSigningReady: Boolean = yunxKeystorePath != null &&
    File(yunxKeystorePath).isFile &&
    !System.getenv("YUNX_KEYSTORE_PASSWORD").isNullOrBlank() &&
    !System.getenv("YUNX_KEY_ALIAS").isNullOrBlank() &&
    !System.getenv("YUNX_KEY_PASSWORD").isNullOrBlank()

android {
    // 独立包名 com.yunx.flutter，minSdk 24，targetSdk 34。
    // 包名与 Kotlin 原版 com.yunx.app 不同，不能覆盖升级原版，但可与其并存；
    // debug 变体再加 .debug 后缀。
    namespace = "com.yunx.flutter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        if (releaseSigningReady) {
            create("release") {
                storeFile = File(yunxKeystorePath!!)
                storePassword = System.getenv("YUNX_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("YUNX_KEY_ALIAS")
                keyPassword = System.getenv("YUNX_KEY_PASSWORD")
            }
        }
    }

    defaultConfig {
        applicationId = "com.yunx.flutter"
        minSdk = 24
        targetSdk = 34
        // versionCode 取自 pubspec 的 +1；versionName 不能直接用 flutter.versionName，
        // Flutter 会把 1.0.0-beta+1 解析成 1.0。这里显式覆盖，升版本时同步
        // pubspec.yaml、lib/core/constants.dart 与本行。
        versionCode = flutter.versionCode
        versionName = "1.0.0-beta"
    }

    // 关掉 release 构建的 lint：当前 AGP/lint 在 JDK 21 上解析第三方插件
    // （webview_flutter_android）的 JavaDoc 时会崩（NoSuchMethodError: List.removeLast）。
    // 代码质量由 flutter analyze 把关，lintVital 在这里没有额外收益。
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    // 测试构建只出 arm64：部分插件（如 jni/sqlite3）会自带 armeabi-v7a/x86_64，
    // Flutter 的 target-platform 只能裁掉引擎侧产物，这里再把插件 so 一并排除。
    // 只在 CI 传入 -PyunxArm64Only=true 时生效，正常发布包仍保留多 ABI。
    packaging {
        jniLibs {
            // APK 内的 native 库默认按原样存储（minSdk 24 时 extractNativeLibs=false），
            // Gopeed 的 libgojni.so 单个就有 57 MB，直接决定安装包约 83 MB。
            // 打开压缩后 APK 可降到约 38 MB；代价是安装时把 .so 解压到 /data，
            // 安装后占用增加约 35 MB，首次启动略慢。
            useLegacyPackaging = true
            if (project.hasProperty("yunxArm64Only")) {
                excludes += setOf(
                    "lib/armeabi-v7a/**",
                    "lib/x86/**",
                    "lib/x86_64/**",
                )
            }
        }
    }

    buildTypes {
        debug {
            // 迁移期与原版共存
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
        }
        release {
            // 没配证书时【不签名】，产出 app-release-unsigned.apk。
            // 这是刻意的：APK 一旦被签过名，签名就固定了，无法再换成自己的证书
            // （只能做二次签名，包内会出现两套签名块）。交给使用者自行签名更干净。
            signingConfig = if (releaseSigningReady) {
                signingConfigs.getByName("release")
            } else {
                null
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation(files("libs/libgopeed.aar"))
    implementation("androidx.documentfile:documentfile:1.0.1")
}

flutter {
    source = "../.."
}
