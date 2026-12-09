package com.yunx.app

import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.ContentValues
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Color
import android.media.MediaScannerConnection
import android.provider.MediaStore
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import androidx.documentfile.provider.DocumentFile
import com.yunx.app.crash.CrashActivity
import com.yunx.app.crash.CrashReport
import com.yunx.libgopeed.Libgopeed
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Environment
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import android.util.Base64
import android.util.Log
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.URLDecoder
import java.security.KeyStore
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {

    private val installLogLock = Any()
    private var deepLinkChannel: MethodChannel? = null
    private var deepLinkReady = false
    private var pendingDeepLink: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureEdgeToEdge()
        installCrashLogger()
        syncLinkOpenTargets()
        // 只在首次创建时消费启动 intent：配置变化 / 进程重建会重放同一个 intent。
        if (savedInstanceState == null) captureDeepLink(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureDeepLink(intent)
    }

    /** 内容延伸到系统栏下方，避免部分设备在顶部留出黑色状态栏。 */
    private fun configureEdgeToEdge() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
        }
        val night = (resources.configuration.uiMode and
            Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        WindowCompat.getInsetsController(window, window.decorView).apply {
            isAppearanceLightStatusBars = !night
            isAppearanceLightNavigationBars = !night
        }
    }

    private fun captureDeepLink(intent: Intent?) {
        val payload = deepLinkPayload(intent) ?: return
        val channel = deepLinkChannel
        if (channel == null || !deepLinkReady) {
            pendingDeepLink = payload
        } else {
            channel.invokeMethod("open", payload)
        }
    }

    private fun deepLinkPayload(intent: Intent?): Map<String, String>? {
        if (intent == null) return null
        val text: String?
        val source: String
        when (intent.action) {
            Intent.ACTION_VIEW -> {
                text = viewText(intent.dataString)
                source = "link"
            }
            Intent.ACTION_SEND -> {
                text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
                source = "share"
            }
            Intent.ACTION_PROCESS_TEXT -> {
                text = intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)
                    ?.toString()?.trim()
                source = "process"
            }
            else -> return null
        }
        if (text.isNullOrEmpty()) return null
        return mapOf("text" to text, "source" to source)
    }

    /** ACTION_VIEW 的 data：`yunx://` 拆出真实链接，http(s) 原样返回。 */
    private fun viewText(data: String?): String? {
        val raw = data?.trim().orEmpty()
        if (raw.isEmpty()) return null
        if (!raw.startsWith("yunx://", ignoreCase = true)) return raw
        val url = queryParam(raw, "url")?.let(::urlDecode)?.trim().orEmpty()
        if (url.isEmpty()) return null
        val pwd = queryParam(raw, "pwd")?.let(::urlDecode)?.trim().orEmpty()
        if (pwd.isEmpty() || url.contains("pwd=", ignoreCase = true)) return url
        return url + if (url.contains('?')) "&pwd=$pwd" else "?pwd=$pwd"
    }

    private fun queryParam(data: String, name: String): String? {
        val query = data.substringAfter('?', "")
        if (query.isEmpty()) return null
        return query.split('&')
            .firstOrNull { it.substringBefore('=') == name }
            ?.substringAfter('=', "")
            ?.takeIf { it.isNotEmpty() }
    }

    private fun urlDecode(value: String): String =
        runCatching { URLDecoder.decode(value, "UTF-8") }.getOrDefault(value)

    private fun setupDeepLinkChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DEEP_LINK_CHANNEL,
        )
        deepLinkChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    result.success(null)
                    deepLinkReady = true
                    val pending = pendingDeepLink
                    pendingDeepLink = null
                    if (pending != null) channel.invokeMethod("open", pending)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun setupLinkOpenChannel(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LINK_OPEN_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(
                    linkOpenAliases.mapValues { (id, _) ->
                        linkOpenPrefs.getBoolean(id, true)
                    },
                )
                "setEnabled" -> {
                    val id = call.argument<String>("id")
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    val alias = id?.let(linkOpenAliases::get)
                    if (id == null || alias == null) {
                        result.error("bad_args", "unknown link target", null)
                    } else {
                        linkOpenPrefs.edit().putBoolean(id, enabled).apply()
                        applyLinkOpenComponent(alias, enabled)
                        result.success(true)
                    }
                }
                "openSettings" -> {
                    openLinkHandlingSettings()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private val linkOpenPrefs: SharedPreferences by lazy {
        getSharedPreferences("yunx_link_open", MODE_PRIVATE)
    }

    /** alias 必须与 AndroidManifest.xml 里的 activity-alias 逐字一致。 */
    private val linkOpenAliases: Map<String, String> = linkedMapOf(
        "quark" to "com.yunx.app.link.QuarkLink",
        "uc" to "com.yunx.app.link.UcLink",
        "xunlei" to "com.yunx.app.link.XunleiLink",
        "baidu" to "com.yunx.app.link.BaiduLink",
        "c139" to "com.yunx.app.link.C139Link",
        "pan123" to "com.yunx.app.link.Pan123Link",
        "pan115" to "com.yunx.app.link.Pan115Link",
        "guangya" to "com.yunx.app.link.GuangyaLink",
        "lanzou" to "com.yunx.app.link.LanzouLink",
        "video" to "com.yunx.app.link.VideoLink",
        "yunx" to "com.yunx.app.link.YunxLink",
        "share" to "com.yunx.app.link.ShareLink",
        "processText" to "com.yunx.app.link.ProcessTextLink",
    )

    private fun syncLinkOpenTargets() {
        for ((id, alias) in linkOpenAliases) {
            applyLinkOpenComponent(alias, linkOpenPrefs.getBoolean(id, true))
        }
    }

    private fun applyLinkOpenComponent(alias: String, enabled: Boolean) {
        try {
            val pm = packageManager
            val desired = if (enabled) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            }
            val component = ComponentName(this, alias)
            if (pm.getComponentEnabledSetting(component) == desired) return
            pm.setComponentEnabledSetting(
                component,
                desired,
                PackageManager.DONT_KILL_APP,
            )
        } catch (e: Exception) {
            Log.w("YunX-Link", "设置链接唤起组件失败：$alias enabled=$enabled", e)
        }
    }

    private fun openLinkHandlingSettings() {
        val packageUri = Uri.parse("package:$packageName")
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            Intent(Settings.ACTION_APP_OPEN_BY_DEFAULT_SETTINGS, packageUri)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri)
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(intent)
        } catch (_: Exception) {
            openAppDetails()
        }
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingBackupFileResult: MethodChannel.Result? = null
    private var pendingDirectoryResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        setupDeepLinkChannel(flutterEngine)
        setupLinkOpenChannel(flutterEngine)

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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUTH_BACKUP_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "encrypt" -> {
                        val password = call.argument<String>("password")
                        val content = call.argument<String>("content")
                        if (password == null || content == null) {
                            result.error("bad_args", "password/content required", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val encrypted = AuthBackupCrypto.encrypt(
                                    password,
                                    content.toByteArray(Charsets.UTF_8),
                                )
                                runOnUiThread { result.success(encrypted) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("encrypt_failed", e.message, null) }
                            }
                        }.start()
                    }
                    "decrypt" -> {
                        val password = call.argument<String>("password")
                        val content = call.argument<String>("content")
                        if (password == null || content == null) {
                            result.error("bad_args", "password/content required", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val plain = String(
                                    AuthBackupCrypto.decrypt(password, content),
                                    Charsets.UTF_8,
                                )
                                runOnUiThread { result.success(plain) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("decrypt_failed", e.message, null) }
                            }
                        }.start()
                    }
                    "saveToDownloads" -> {
                        val name = call.argument<String>("name")
                        val content = call.argument<String>("content")
                        if (name == null || content == null) {
                            result.error("bad_args", "name/content required", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                saveToDownloads(name, content)
                                runOnUiThread { result.success(name) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("save_failed", e.message, null) }
                            }
                        }.start()
                    }
                    "pickBackupFile" -> {
                        if (pendingBackupFileResult != null) {
                            result.error("busy", "file picker already running", null)
                            return@setMethodCallHandler
                        }
                        try {
                            pendingBackupFileResult = result
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(
                                    Intent.EXTRA_MIME_TYPES,
                                    arrayOf("application/json", "application/octet-stream", "text/plain", "*/*"),
                                )
                            }
                            startActivityForResult(intent, REQUEST_BACKUP_FILE)
                        } catch (e: Exception) {
                            pendingBackupFileResult = null
                            result.error("pick_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DOWNLOAD_STORAGE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveFile" -> {
                        val path = call.argument<String>("path")
                        val fileName = call.argument<String>("fileName")
                        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                        val treeUri = call.argument<String>("treeUri") ?: ""
                        if (path == null || fileName == null) {
                            result.error("bad_args", "path/fileName required", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val saved = saveDownloadFile(path, fileName, mimeType, treeUri)
                                runOnUiThread { result.success(saved) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("save_failed", e.message, null) }
                            }
                        }.start()
                    }
                    "pickDirectory" -> {
                        if (pendingDirectoryResult != null) {
                            result.error("busy", "directory picker already running", null)
                            return@setMethodCallHandler
                        }
                        try {
                            pendingDirectoryResult = result
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                                addFlags(
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                                        Intent.FLAG_GRANT_PREFIX_URI_PERMISSION,
                                )
                            }
                            startActivityForResult(intent, REQUEST_DOWNLOAD_DIRECTORY)
                        } catch (e: Exception) {
                            pendingDirectoryResult = null
                            result.error("pick_failed", e.message, null)
                        }
                    }
                    "deleteFile" -> {
                        Thread {
                            try {
                                deleteDownloadFile(
                                    call.argument<String>("uri") ?: "",
                                    call.argument<String>("path") ?: "",
                                )
                                runOnUiThread { result.success(null) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("delete_failed", e.message, null) }
                            }
                        }.start()
                    }
                    "openFile" -> {
                        try {
                            openDownloadFile(
                                call.argument<String>("uri") ?: "",
                                call.argument<String>("path") ?: "",
                                call.argument<String>("mimeType") ?: "",
                            )
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("open_failed", e.message, null)
                        }
                    }
                    "installApk" -> {
                        try {
                            result.success(
                                installDownloadedApk(
                                    uriString = call.argument<String>("uri") ?: "",
                                    path = call.argument<String>("path") ?: "",
                                    fileName = call.argument<String>("fileName") ?: "",
                                    taskId = call.argument<Int>("taskId") ?: -1,
                                ),
                            )
                        } catch (e: Exception) {
                            result.error("install_failed", e.message, null)
                        }
                    }
                    "saveImage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "yunx_qr.webp"
                        val mimeType = call.argument<String>("mimeType") ?: "image/webp"
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("bad_args", "bytes required", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val saved = saveImageToGallery(bytes, fileName, mimeType)
                                runOnUiThread { result.success(saved) }
                            } catch (e: SecurityException) {
                                runOnUiThread { result.error("permission_required", e.message, null) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("save_failed", e.message, null) }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DOWNLOAD_SERVICE_CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "start", "update" -> {
                            val title = call.argument<String>("title") ?: "正在下载"
                            val text = call.argument<String>("text") ?: ""
                            val progress = call.argument<Int>("progress") ?: 0
                            if (call.method == "start") {
                                DownloadForegroundService.start(this, title, text, progress)
                            } else {
                                DownloadForegroundService.update(this, title, text, progress)
                            }
                            result.success(null)
                        }
                        "stop" -> {
                            DownloadForegroundService.stop(this)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("foreground_failed", e.message, null)
                }
            }

        // Gopeed 核心以本地 REST 服务运行，Flutter 通过 127.0.0.1 调用
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, GOPEED_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val config = call.argument<String>("config")
                        if (config == null) {
                            result.error("bad_args", "config required", null)
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(Libgopeed.start(config))
                        } catch (e: Throwable) {
                            result.error("gopeed_start", e.message, null)
                        }
                    }
                    "stop" -> {
                        try {
                            Libgopeed.stop()
                            result.success(null)
                        } catch (e: Throwable) {
                            result.error("gopeed_stop", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYSTEM_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setAppIconVariant" -> {
                        val variant = call.argument<Int>("variant") ?: 0
                        setAppIconVariant(if (variant == 1) 1 else 0)
                        result.success(null)
                    }
                    "systemAccentColor" -> {
                        val id = resources.getIdentifier(
                            "system_accent1_500", "color", "android"
                        )
                        val color = if (id != 0) {
                            resources.getColor(id, theme)
                        } else {
                            0xFF415F91.toInt()
                        }
                        result.success(color)
                    }
                    "testCrash" -> {
                        result.success(null)
                        Handler(Looper.getMainLooper()).post {
                            throw RuntimeException("YunX manual crash capture test")
                        }
                    }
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

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQUEST_BACKUP_FILE -> handleBackupFileResult(resultCode, data)
            REQUEST_DOWNLOAD_DIRECTORY -> handleDirectoryResult(resultCode, data)
        }
    }

    private fun handleBackupFileResult(resultCode: Int, data: Intent?) {
        val pending = pendingBackupFileResult
        pendingBackupFileResult = null
        if (resultCode != RESULT_OK || data?.data == null) {
            pending?.success(null)
            return
        }
        try {
            val uri = data.data!!
            val name = contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val index = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                if (index >= 0 && cursor.moveToFirst()) cursor.getString(index) else null
            } ?: "auth_backup.json"
            val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                ?: throw IllegalStateException("无法读取文件")
            if (bytes.size > 20 * 1024 * 1024) {
                throw IllegalStateException("备份文件过大")
            }
            pending?.success(mapOf("name" to name, "content" to String(bytes, Charsets.UTF_8)))
        } catch (e: Exception) {
            pending?.error("read_failed", e.message, null)
        }
    }

    private fun handleDirectoryResult(resultCode: Int, data: Intent?) {
        val pending = pendingDirectoryResult
        pendingDirectoryResult = null
        if (resultCode != RESULT_OK || data?.data == null) {
            pending?.success(null)
            return
        }
        try {
            val uri = data.data!!
            val flags = data.flags and (
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
            contentResolver.takePersistableUriPermission(uri, flags)
            val name = DocumentFile.fromTreeUri(this, uri)?.name
                ?: uri.lastPathSegment
                ?: "Download"
            pending?.success(mapOf("uri" to uri.toString(), "name" to name))
        } catch (e: Exception) {
            pending?.error("pick_failed", e.message, null)
        }
    }


    private fun uniqueMediaName(name: String, relativePath: String): String {
        var candidate = name
        var index = 1
        while (true) {
            val projection = arrayOf(MediaStore.MediaColumns._ID)
            val selection = "${MediaStore.Downloads.DISPLAY_NAME}=? AND ${MediaStore.Downloads.RELATIVE_PATH}=?"
            val exists = contentResolver.query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                projection,
                selection,
                arrayOf(candidate, relativePath),
                null,
            )?.use { it.moveToFirst() } ?: false
            if (!exists) return candidate
            candidate = suffixName(name, index++)
        }
    }

    private fun suffixName(name: String, index: Int): String {
        val dot = name.lastIndexOf('.')
        return if (dot <= 0) "$name ($index)" else
            name.substring(0, dot) + " ($index)" + name.substring(dot)
    }


    /**
     * 安装已下载 APK，逐行为对齐 Kotlin 原版 DownloadScreen.installApk：
     * content:// 直接交给安装器，普通路径经 FileProvider 转 content://，不复制文件。
     * 失败原因写入 files/logs/install.log，可在「设置 → 运行日志」查看。
     */
    @Suppress("DEPRECATION")
    private fun installDownloadedApk(
        uriString: String,
        path: String,
        fileName: String,
        taskId: Int,
    ): String {
        logApkInstall("===== 安装请求 任务#$taskId =====")
        logApkInstall(
            "设备=${Build.MANUFACTURER} ${Build.MODEL}, Android " +
                "${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
        )
        logApkInstall("saveUri=${uriString.ifBlank { "<空>" }}")
        logApkInstall("fileName=${fileName.ifBlank { "<空>" }}")
        logApkInstall(
            "workPath=${path.ifBlank { "<空>" }}" +
                " (存在=${path.isNotBlank() && File(path).exists()})",
        )
        logApkInstall(
            "canRequestPackageInstalls=" +
                (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                    packageManager.canRequestPackageInstalls()),
        )
        // 与 Kotlin 一致：保存位置为空时直接提示文件不存在，不拿已删除的工作目录兜底。
        if (uriString.isBlank()) {
            logApkInstall("结果: not_found（saveUri 为空）")
            return "not_found"
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            try {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName"),
                    ),
                )
            } catch (e: Exception) {
                logApkInstall("结果: failed（打开未知来源授权页异常）: $e")
                return "failed"
            }
            logApkInstall("结果: permission_required（已打开未知来源授权页）")
            return "permission_required"
        }
        val uri = try {
            if (uriString.startsWith("content://")) {
                Uri.parse(uriString)
            } else {
                // Android 9 及以下的保存结果是 file:// URI（Kotlin 原版存的是绝对路径），
                // 先取出真实路径再交给 FileProvider，否则 File("file://...") 会解析失败。
                val filePath = if (uriString.startsWith("file:")) {
                    Uri.parse(uriString).path
                } else {
                    uriString
                }
                if (filePath.isNullOrBlank()) {
                    logApkInstall("结果: failed（无法解析安装文件路径）")
                    return "failed"
                }
                logApkInstall(
                    "安装文件=$filePath (存在=${File(filePath).exists()}, " +
                        "大小=${File(filePath).length()})",
                )
                FileProvider.getUriForFile(
                    this,
                    "$packageName.fileprovider",
                    File(filePath),
                )
            }
        } catch (e: Exception) {
            logApkInstall("结果: failed（解析安装源异常）: $e")
            return "failed"
        }
        logApkInstall("安装源: scheme=${uri.scheme}, uri=$uri")
        logApkDiagnostics(uri)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        logResolvedInstallers(intent)
        return try {
            startActivity(Intent.createChooser(intent, "安装应用"))
            logApkInstall("结果: ok（已拉起安装器）")
            logApkDeepDiagnostics(uri)
            "ok"
        } catch (e: Exception) {
            logApkInstall("结果: failed（拉起安装器异常）: $e")
            "failed"
        }
    }

    /** 安装前同步记录：URI 类型、MediaStore 记录、可读性与安装器解析结果。 */
    private fun logApkDiagnostics(uri: Uri) {
        try {
            logApkInstall("getType=${contentResolver.getType(uri)}")
            try {
                contentResolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val name = cursor.getString(0)
                        val size = if (cursor.isNull(1)) {
                            "null"
                        } else {
                            cursor.getLong(1).toString()
                        }
                        logApkInstall("OpenableColumns: name=$name, size=$size")
                    } else {
                        logApkInstall("OpenableColumns: 无记录")
                    }
                }
            } catch (e: Exception) {
                logApkInstall("OpenableColumns 查询异常: $e")
            }
            if (uri.authority == MediaStore.AUTHORITY) {
                try {
                    val columns = buildList {
                        add(MediaStore.MediaColumns.DISPLAY_NAME)
                        add(MediaStore.MediaColumns.MIME_TYPE)
                        add(MediaStore.MediaColumns.SIZE)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                            add(MediaStore.MediaColumns.RELATIVE_PATH)
                            add(MediaStore.MediaColumns.IS_PENDING)
                        }
                    }.toTypedArray()
                    contentResolver.query(uri, columns, null, null, null)
                        ?.use { cursor ->
                            if (cursor.moveToFirst()) {
                                val values = columns.joinToString(", ") { column ->
                                    val index = cursor.getColumnIndex(column)
                                    val value = when {
                                        index < 0 -> "?"
                                        cursor.isNull(index) -> "null"
                                        else -> cursor.getString(index)
                                    }
                                    "$column=$value"
                                }
                                logApkInstall("MediaStore: $values")
                            }
                        }
                } catch (e: Exception) {
                    logApkInstall("MediaStore 查询异常: $e")
                }
            }
            try {
                val length = contentResolver
                    .openAssetFileDescriptor(uri, "r")
                    ?.use { it.length } ?: -1L
                logApkInstall("AssetFileDescriptor.length=$length")
            } catch (e: Exception) {
                logApkInstall("AssetFileDescriptor 打开异常: $e")
            }
            try {
                contentResolver.openInputStream(uri)?.use { input ->
                    val head = ByteArray(16)
                    val read = input.read(head)
                    if (read > 0) {
                        logApkInstall(
                            "流头16字节=" + head.take(read).joinToString(" ") {
                                "%02x".format(it.toInt() and 0xFF)
                            },
                        )
                    } else {
                        logApkInstall("流头读取=0 字节")
                    }
                } ?: logApkInstall("openInputStream=null")
            } catch (e: Exception) {
                logApkInstall("openInputStream 异常: $e")
            }
        } catch (e: Exception) {
            logApkInstall("诊断异常: $e")
        }
    }

    /** 安装器拉起后只读深诊断：完整字节数、SHA-256、APK 解析与签名情况。 */
    @Suppress("DEPRECATION")
    private fun logApkDeepDiagnostics(uri: Uri) {
        Thread {
            val started = System.currentTimeMillis()
            try {
                val input = contentResolver.openInputStream(uri)
                if (input == null) {
                    logApkInstall("深诊断: openInputStream=null")
                } else {
                    var total = 0L
                    val digest = MessageDigest.getInstance("SHA-256")
                    input.use { stream ->
                        val buffer = ByteArray(256 * 1024)
                        while (true) {
                            val read = stream.read(buffer)
                            if (read < 0) break
                            if (read == 0) continue
                            digest.update(buffer, 0, read)
                            total += read
                        }
                    }
                    logApkInstall(
                        "深诊断: 读取=$total 字节, " +
                            "sha256=" + digest.digest().joinToString("") {
                                "%02x".format(it.toInt() and 0xFF)
                            } + ", 耗时=${System.currentTimeMillis() - started}ms",
                    )
                    val info = contentResolver
                        .openFileDescriptor(uri, "r")?.use { pfd ->
                            packageManager.getPackageArchiveInfo(
                                "/proc/self/fd/${pfd.fd}",
                                PackageManager.GET_SIGNATURES,
                            )
                        }
                    if (info == null) {
                        logApkInstall("深诊断: APK 解析失败（可能已损坏或未签名）")
                    } else {
                        logApkInstall(
                            "深诊断: 包名=${info.packageName}, " +
                                "versionCode=${info.versionCode}, " +
                                "已签名=${!info.signatures.isNullOrEmpty()}",
                        )
                    }
                }
            } catch (e: Exception) {
                logApkInstall("深诊断异常: $e")
            }
        }.start()
    }

    private fun logResolvedInstallers(intent: Intent) {
        try {
            val resolved = packageManager.queryIntentActivities(
                intent,
                PackageManager.MATCH_DEFAULT_ONLY,
            )
            logApkInstall(
                "可处理安装的应用=${resolved.size} 个: " +
                    resolved.joinToString {
                        "${it.activityInfo.packageName}/${it.activityInfo.name}"
                    },
            )
        } catch (e: Exception) {
            logApkInstall("查询安装器异常: $e")
        }
    }

    /** 安装诊断日志：写入 files/logs/install.log，「运行日志」页会自动读取。 */
    private fun logApkInstall(message: String) {
        val line = "[${
            SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.US).format(Date())
        }] $message"
        Log.i("YunX-Install", line)
        try {
            val dir = File(filesDir, "logs")
            if (!dir.exists() && !dir.mkdirs()) return
            val file = File(dir, "install.log")
            synchronized(installLogLock) {
                if (file.exists() && file.length() > 512 * 1024) file.delete()
                file.appendText("$line\n", Charsets.UTF_8)
            }
        } catch (_: Exception) {
            // 日志失败不能影响安装
        }
    }

    /** 下载任务的相对路径：文件夹下载形如「相册/2024/a.jpg」。 */
    private data class DownloadRelativePath(val directory: String, val name: String)

    private fun splitDownloadRelativePath(fileName: String): DownloadRelativePath {
        val normalized = fileName.replace('\\', '/')
        val parts = normalized.split('/').filter { it.isNotBlank() }
        val unsafe = normalized.startsWith('/') ||
            parts.isEmpty() ||
            parts.any { it == "." || it == ".." }
        if (unsafe) {
            val raw = parts.lastOrNull() ?: "download"
            return DownloadRelativePath("", sanitizeDownloadName(raw))
        }
        // 以 '/' 结尾表示只给了目录：文件名用兜底名，目录保留。
        val missingName = normalized.endsWith('/')
        val rawName = if (missingName) "" else parts.last()
        val rawDirectory = if (missingName) parts else parts.dropLast(1)
        val directory = rawDirectory
            .take(32)
            .joinToString("/") { sanitizeDownloadName(it).ifBlank { "folder" } }
        return DownloadRelativePath(
            directory = directory,
            name = sanitizeDownloadName(rawName).ifBlank { "download" },
        )
    }

    private fun sanitizeDownloadName(name: String): String =
        name.replace(Regex("[\\\\/:*?\"<>|\\x00-\\x1f]"), "_").trim().take(120)

    /** 把 Dart 下载好的赞赏码写入系统相册。Android 9- 需要存储权限。 */
    private fun saveImageToGallery(
        bytes: ByteArray,
        fileName: String,
        mimeType: String,
    ): Map<String, String> {
        val safeName = sanitizeDownloadName(fileName).ifEmpty {
            "yunx_qr_${System.currentTimeMillis()}.webp"
        }
        if (Build.VERSION.SDK_INT >= 29) {
            val relative = "${Environment.DIRECTORY_PICTURES}/YunX/"
            val displayName = uniqueImageName(safeName, relative)
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, displayName)
                put(MediaStore.Images.Media.MIME_TYPE, mimeType)
                put(MediaStore.Images.Media.RELATIVE_PATH, relative)
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                values,
            ) ?: throw IllegalStateException("无法创建相册图片")
            try {
                contentResolver.openOutputStream(uri)?.use { output ->
                    output.write(bytes)
                } ?: throw IllegalStateException("无法写入相册图片")
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
                return mapOf("uri" to uri.toString(), "fileName" to displayName)
            } catch (e: Exception) {
                try { contentResolver.delete(uri, null, null) } catch (_: Exception) {}
                throw e
            }
        }
        if (checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            throw SecurityException("需要存储权限才能保存到相册")
        }
        @Suppress("DEPRECATION")
        val pictures = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_PICTURES
        )
        val dir = File(pictures, "YunX")
        if (!dir.exists() && !dir.mkdirs()) {
            throw IllegalStateException("无法创建相册目录")
        }
        var target = File(dir, safeName)
        var index = 1
        while (target.exists()) target = File(dir, suffixName(safeName, index++))
        target.writeBytes(bytes)
        MediaScannerConnection.scanFile(
            this,
            arrayOf(target.absolutePath),
            arrayOf(mimeType),
            null,
        )
        return mapOf("uri" to Uri.fromFile(target).toString(), "fileName" to target.name)
    }

    private fun uniqueImageName(name: String, relativePath: String): String {
        var candidate = name
        var index = 1
        while (true) {
            val projection = arrayOf(MediaStore.MediaColumns._ID)
            val selection =
                "${MediaStore.Images.Media.DISPLAY_NAME}=? AND " +
                    "${MediaStore.Images.Media.RELATIVE_PATH}=?"
            val exists = contentResolver.query(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                projection,
                selection,
                arrayOf(candidate, relativePath),
                null,
            )?.use { it.moveToFirst() } ?: false
            if (!exists) return candidate
            candidate = suffixName(name, index++)
        }
    }

    private fun saveDownloadFile(
        path: String,
        fileName: String,
        mimeType: String,
        treeUri: String = "",
    ): Map<String, String> {
        val source = File(path)
        if (!source.isFile) throw IllegalStateException("下载临时文件不存在")
        val relativePath = splitDownloadRelativePath(fileName)
        if (treeUri.isNotEmpty()) {
            return saveToTree(source, relativePath, mimeType, treeUri)
        }
        if (Build.VERSION.SDK_INT >= 29) {
            val relative = buildString {
                append(Environment.DIRECTORY_DOWNLOADS).append('/')
                if (relativePath.directory.isNotEmpty()) {
                    append(relativePath.directory).append('/')
                }
            }
            val displayName = uniqueMediaName(relativePath.name, relative)
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, displayName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, relative)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("无法创建下载文件")
            try {
                contentResolver.openOutputStream(uri)?.use { output ->
                    source.inputStream().use { input -> input.copyTo(output, 64 * 1024) }
                } ?: throw IllegalStateException("无法写入下载文件")
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
                source.delete()
                return mapOf("uri" to uri.toString(), "fileName" to displayName)
            } catch (e: Exception) {
                try { contentResolver.delete(uri, null, null) } catch (_: Exception) {}
                throw e
            }
        }
        @Suppress("DEPRECATION")
        val publicDir = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_DOWNLOADS
        )
        val dir = if (relativePath.directory.isEmpty()) {
            publicDir
        } else {
            File(publicDir, relativePath.directory)
        }
        if (!dir.exists() && !dir.mkdirs()) throw IllegalStateException("无法创建下载目录")
        var target = File(dir, relativePath.name)
        var index = 1
        while (target.exists()) target = File(dir, suffixName(relativePath.name, index++))
        source.inputStream().use { input ->
            target.outputStream().use { output -> input.copyTo(output, 64 * 1024) }
        }
        source.delete()
        return mapOf("uri" to Uri.fromFile(target).toString(), "fileName" to target.name)
    }

    private fun saveToTree(
        source: File,
        relativePath: DownloadRelativePath,
        mimeType: String,
        treeUri: String,
    ): Map<String, String> {
        val tree = DocumentFile.fromTreeUri(this, Uri.parse(treeUri))
            ?: throw IllegalStateException("自定义下载目录不可用，请重新选择")
        if (!tree.exists() || !tree.canWrite()) {
            throw IllegalStateException("自定义下载目录不可用，请重新选择")
        }
        var parent = tree
        for (part in relativePath.directory.split('/').filter { it.isNotBlank() }) {
            val existing = parent.findFile(part)
            val child = if (existing != null && existing.isDirectory) {
                existing
            } else {
                parent.createDirectory(part)
                    ?: throw IllegalStateException("无法在自定义下载目录创建子目录「$part」")
            }
            if (!child.isDirectory) {
                throw IllegalStateException("无法在自定义下载目录创建子目录「$part」")
            }
            parent = child
        }
        // 逐级进入后目录可能被系统回收写权限，再确认一次。
        if (!parent.exists() || !parent.canWrite()) {
            throw IllegalStateException("自定义下载目录不可用，请重新选择")
        }
        var candidate = relativePath.name
        var index = 1
        while (parent.findFile(candidate) != null) {
            candidate = suffixName(relativePath.name, index++)
        }
        val document = parent.createFile(mimeType, candidate)
            ?: throw IllegalStateException("无法在自定义下载目录创建文件")
        try {
            contentResolver.openOutputStream(document.uri)?.use { output ->
                source.inputStream().use { input -> input.copyTo(output, 64 * 1024) }
            } ?: throw IllegalStateException("无法写入自定义下载目录")
            source.delete()
            return mapOf("uri" to document.uri.toString(), "fileName" to candidate)
        } catch (e: Exception) {
            try { document.delete() } catch (_: Exception) {}
            throw e
        }
    }

    private fun deleteDownloadFile(uri: String, path: String) {
        if (uri.startsWith("content:")) {
            contentResolver.delete(Uri.parse(uri), null, null)
            return
        }
        val target = when {
            path.isNotEmpty() -> File(path)
            uri.startsWith("file:") -> File(Uri.parse(uri).path ?: return)
            else -> return
        }
        target.delete()
    }

    private fun openDownloadFile(uri: String, path: String, mimeType: String) {
        val parsed = when {
            uri.startsWith("content:") -> Uri.parse(uri)
            uri.startsWith("file:") -> {
                val file = File(Uri.parse(uri).path ?: throw IllegalStateException("文件不存在"))
                FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            }
            path.isNotEmpty() -> FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                File(path),
            )
            else -> throw IllegalStateException("文件不存在")
        }
        val type = mimeType.ifEmpty { "application/octet-stream" }
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(parsed, type)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            throw IllegalStateException("没有可以打开该文件的应用")
        }
    }

    private fun saveToDownloads(name: String, content: String) {
        val bytes = content.toByteArray(Charsets.UTF_8)
        if (Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, "application/octet-stream")
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            }
            val uri = contentResolver.insert(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                values,
            ) ?: throw IllegalStateException("无法创建下载文件")
            contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("无法写入下载文件")
        } else {
            @Suppress("DEPRECATION")
            val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            if (!dir.exists() && !dir.mkdirs()) throw IllegalStateException("无法创建下载目录")
            File(dir, name).writeBytes(bytes)
        }
    }

    private fun setAppIconVariant(variant: Int) {
        val classic = ComponentName(packageName, "$packageName.MainActivity")
        val alternate = ComponentName(packageName, "$packageName.MainActivityIcon2")
        val enabled = if (variant == 1) alternate else classic
        val disabled = if (variant == 1) classic else alternate
        packageManager.setComponentEnabledSetting(
            disabled,
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP,
        )
        packageManager.setComponentEnabledSetting(
            enabled,
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP,
        )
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


    /**
     * 捕获 Java/Kotlin 线程未捕获异常：先落盘完整报告，再交给 :crash 进程展示。
     * NDK 的 SIGSEGV 不在 JVM handler 范围内，日志页仍会显示最后一条 Flutter 日志。
     */
    private fun installCrashLogger() {
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            var launched = false
            try {
                val report = CrashReport.write(applicationContext, thread, error)
                val intent = Intent(this, CrashActivity::class.java).apply {
                    putExtra(CrashReport.EXTRA_PATH, report.absolutePath)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
                }
                startActivity(intent)
                launched = true
            } catch (_: Throwable) {
                // 崩溃页启动失败不能遮住原始崩溃
            }
            if (launched) {
                // CrashActivity 运行在独立 :crash 进程，留出启动时间后结束当前进程。
                Handler(Looper.getMainLooper()).postDelayed({
                    Process.killProcess(Process.myPid())
                }, 700)
            } else {
                previous?.uncaughtException(thread, error)
            }
        }
    }

    companion object {
        private const val CRYPTO_CHANNEL = "yunx/legacy_crypto"
        private const val COOKIE_CHANNEL = "yunx/webview_cookie"
        private const val SYSTEM_CHANNEL = "yunx/system"
        private const val GOPEED_CHANNEL = "yunx/gopeed"
        private const val PERMISSION_CHANNEL = "yunx/permissions"
        private const val AUTH_BACKUP_CHANNEL = "yunx/auth_backup"
        private const val DOWNLOAD_STORAGE_CHANNEL = "yunx/download_storage"
        private const val DOWNLOAD_SERVICE_CHANNEL = "yunx/download_service"
        private const val DEEP_LINK_CHANNEL = "yunx/deep_links"
        private const val LINK_OPEN_CHANNEL = "yunx/link_open"
        private const val REQUEST_NOTIFICATIONS = 4101
        private const val REQUEST_STORAGE = 4102
        private const val REQUEST_BACKUP_FILE = 4201
        private const val REQUEST_DOWNLOAD_DIRECTORY = 4202
        private const val PREFIX = "yunx:v1"
        private const val KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "yunx.account.credentials.v1"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_TAG_BITS = 128
    }
}
