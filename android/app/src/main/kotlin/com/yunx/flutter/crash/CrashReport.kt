package com.yunx.flutter.crash

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** 崩溃报告落盘与格式化。 */
object CrashReport {
    const val EXTRA_PATH = "crash_report_path"

    fun write(context: Context, thread: Thread, throwable: Throwable): File {
        val dir = File(context.filesDir, "crash")
        dir.mkdirs()
        val stamp = SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.US).format(Date())
        val file = File(dir, "crash_$stamp.txt")
        file.writeText(build(context, thread, throwable), Charsets.UTF_8)
        return file
    }

    fun build(context: Context, thread: Thread, throwable: Throwable): String {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        val version = if (Build.VERSION.SDK_INT >= 28) {
            "${info.versionName} (${info.longVersionCode})"
        } else {
            "${info.versionName} (${info.versionCode})"
        }
        val runtime = Runtime.getRuntime()
        return buildString {
            appendLine("=== 云析崩溃报告 ===")
            appendLine("时间: ${SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.US).format(Date())}")
            appendLine("版本: $version")
            appendLine("设备: ${Build.MANUFACTURER} ${Build.MODEL}")
            appendLine("系统: Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
            appendLine("线程: ${thread.name} (id=${thread.id})")
            appendLine("内存: 已用 ${(runtime.totalMemory() - runtime.freeMemory()) / 1024 / 1024} MB / 最大 ${runtime.maxMemory() / 1024 / 1024} MB")
            appendLine()
            appendLine("=== 异常堆栈 ===")
            appendLine(throwable.stackTraceToString())
        }
    }
}
