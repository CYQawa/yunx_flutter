package com.yunx.flutter.crash

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.os.Process
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.yunx.flutter.MainActivity
import java.io.File

/** 独立进程中的崩溃展示页，避免原进程继续崩溃导致白屏。 */
class CrashActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val path = intent.getStringExtra(CrashReport.EXTRA_PATH)
        val report = path?.let { runCatching { File(it).readText() }.getOrNull() }
            ?: "未能读取崩溃报告。\n\n请回到应用后查看「设置 → 运行日志」。"

        val density = resources.displayMetrics.density
        fun dp(value: Int) = (value * density).toInt()
        val scheme = Color.rgb(250, 249, 255)
        val surface = Color.rgb(242, 240, 248)
        val primary = Color.rgb(65, 95, 145)
        val textColor = Color.rgb(27, 27, 31)
        val muted = Color.rgb(68, 71, 78)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(scheme)
            setPadding(dp(24), dp(28), dp(24), dp(20))
        }
        root.addView(TextView(this).apply {
            text = "应用发生崩溃"
            setTextColor(textColor)
            textSize = 26f
            gravity = Gravity.CENTER_HORIZONTAL
        })
        root.addView(TextView(this).apply {
            text = "很抱歉，云析遇到了无法恢复的错误。报告已保存，可复制后反馈给开发者。"
            setTextColor(muted)
            textSize = 14f
            setPadding(0, dp(10), 0, dp(16))
            gravity = Gravity.CENTER_HORIZONTAL
        })
        val scroll = ScrollView(this).apply {
            setBackgroundColor(surface)
            setPadding(dp(14), dp(14), dp(14), dp(14))
        }
        val reportView = TextView(this).apply {
            text = report
            setTextColor(textColor)
            textSize = 12f
            typeface = android.graphics.Typeface.MONOSPACE
            setTextIsSelectable(true)
        }
        scroll.addView(reportView, ViewGroup.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
        ))
        root.addView(scroll, LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            0,
            1f,
        ))

        val copy = Button(this).apply {
            text = "复制崩溃信息"
            setOnClickListener {
                (getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager)
                    .setPrimaryClip(ClipData.newPlainText("YunX 崩溃报告", report))
            }
        }
        val restart = Button(this).apply {
            text = "重启应用"
            setTextColor(primary)
            setOnClickListener {
                val intent = Intent(this@CrashActivity, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
                }
                startActivity(intent)
                finish()
            }
        }
        val exit = Button(this).apply {
            text = "退出应用"
            setOnClickListener {
                finishAffinity()
                Process.killProcess(Process.myPid())
            }
        }
        root.addView(copy)
        root.addView(restart)
        root.addView(exit)
        setContentView(root)
    }
}
