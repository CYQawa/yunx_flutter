package com.yunx.app

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.util.Base64
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {

    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CRYPTO_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "decrypt" -> {
                        val purpose = call.argument<String>("purpose")
                        val value = call.argument<String>("value")
                        if (purpose == null || value == null) {
                            result.error("bad_args", "purpose/value required", null)
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(decryptLegacy(purpose, value))
                        } catch (e: Exception) {
                            // 解不开就如实回报，Flutter 侧保留原密文并标为失效
                            result.error("decrypt_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // 官方 webview 包读不到 HttpOnly Cookie，这里直接问系统 CookieManager
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, COOKIE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCookie" -> {
                        val url = call.argument<String>("url")
                        if (url == null) {
                            result.error("bad_args", "url required", null)
                        } else {
                            result.success(CookieManager.getInstance().getCookie(url) ?: "")
                        }
                    }
                    "clearCookies" -> {
                        CookieManager.getInstance().removeAllCookies { result.success(null) }
                    }
                    else -> result.notImplemented()
                }
            }

        // 未设置密码等场景要把用户送到官网页面：用系统浏览器打开，不在应用内嵌网页
        // 欢迎页/设置页的系统授权：只暴露状态与跳转，真正弹窗由系统 Activity 处理。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PERMISSION_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(permissionStatus())
                    "requestNotifications" -> {
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) !=
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            if (pendingPermissionResult != null) {
                                result.error("busy", "permission request already running", null)
                                return@setMethodCallHandler
                            }
                            pendingPermissionResult = result
                            requestPermissions(
                                arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),
                                REQUEST_NOTIFICATIONS,
                            )
                        } else {
                            result.success(null)
                        }
                    }
                    "requestStorage" -> {
                        if (Build.VERSION.SDK_INT < 29 &&
                            checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            if (pendingPermissionResult != null) {
                                result.error("busy", "permission request already running", null)
                                return@setMethodCallHandler
                            }
                            pendingPermissionResult = result
                            requestPermissions(
                                arrayOf(android.Manifest.permission.WRITE_EXTERNAL_STORAGE),
                                REQUEST_STORAGE,
                            )
                        } else {
                            result.success(null)
                        }
                    }
                    "openNotificationSettings" -> {
                        openNotificationSettings()
                        result.success(null)
                    }
                    "openAppDetails" -> {
                        openAppDetails()
                        result.success(null)
                    }
                    "requestBatteryOptimization" -> {
                        requestBatteryOptimization()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYSTEM_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openUrl" -> {
                        val url = call.argument<String>("url")
                        if (url == null) {
                            result.error("bad_args", "url required", null)
                            return@setMethodCallHandler
                        }
                        try {
                            startActivity(
                                Intent(Intent.ACTION_VIEW, Uri.parse(url))
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("open_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_NOTIFICATIONS || requestCode == REQUEST_STORAGE) {
            pendingPermissionResult?.success(null)
            pendingPermissionResult = null
        }
    }

    private fun permissionStatus(): Map<String, Any> {
        val sdk = Build.VERSION.SDK_INT
        val storageRequired = sdk < 29
        val storageGranted = !storageRequired ||
            checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
        val notificationsEnabled = getSystemService(android.app.NotificationManager::class.java)
            .areNotificationsEnabled()
        val canRequestNotifications = sdk >= 33 &&
            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        val power = getSystemService(PowerManager::class.java)
        return mapOf(
            "sdkInt" to sdk,
            "storageRequired" to storageRequired,
            "storageGranted" to storageGranted,
            "notificationsEnabled" to notificationsEnabled,
            "canRequestNotifications" to canRequestNotifications,
            "batteryIgnored" to power.isIgnoringBatteryOptimizations(packageName),
        )
    }

    private fun openNotificationSettings() {
        try {
            val intent = if (Build.VERSION.SDK_INT >= 26) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            } else {
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                )
            }
            startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) {
            openAppDetails()
        }
    }

    private fun openAppDetails() {
        try {
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        } catch (_: Exception) {
            // 系统设置不可用时保持页面不动，用户仍可跳过。
        }
    }

    private fun requestBatteryOptimization() {
        val power = getSystemService(PowerManager::class.java)
        if (power.isIgnoringBatteryOptimizations(packageName)) return
        try {
            startActivity(
                Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        } catch (_: Exception) {
            try {
                startActivity(
                    Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
            } catch (_: Exception) {
                // 同上，失败不阻断欢迎流程。
            }
        }
    }

    /**
     * 解旧版（2026-10 之前）留下的 `yunx:v1:<iv>:<ciphertext>` 密文。
     *
     * 只读：取不到密钥就抛异常，绝不 generateKey / deleteEntry —— 那会把用户还能读的凭证永久作废。
     * 与 Android 版 PlaintextCredentialCipher 的格式、AAD 完全一致。
     */
    private fun decryptLegacy(purpose: String, stored: String): String {
        if (!stored.startsWith("$PREFIX:")) return stored
        val parts = stored.split(":", limit = 4)
        require(parts.size == 4 && parts[0] == "yunx" && parts[1] == "v1") {
            "Unsupported encrypted credential format"
        }
        val iv = Base64.decode(parts[2], Base64.NO_WRAP)
        val ciphertext = Base64.decode(parts[3], Base64.NO_WRAP)

        val keyStore = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        val key = keyStore.getKey(KEY_ALIAS, null) as? SecretKey
            ?: throw IllegalStateException("legacy key missing")

        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(GCM_TAG_BITS, iv))
        cipher.updateAAD(purpose.toByteArray(Charsets.UTF_8))
        return String(cipher.doFinal(ciphertext), Charsets.UTF_8)
    }

    companion object {
        private const val CRYPTO_CHANNEL = "yunx/legacy_crypto"
        private const val COOKIE_CHANNEL = "yunx/webview_cookie"
        private const val SYSTEM_CHANNEL = "yunx/system"
        private const val PERMISSION_CHANNEL = "yunx/permissions"
        private const val REQUEST_NOTIFICATIONS = 4101
        private const val REQUEST_STORAGE = 4102
        private const val PREFIX = "yunx:v1"
        private const val KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "yunx.account.credentials.v1"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_TAG_BITS = 128
    }
}
