package com.yunx.app

import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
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
        private const val CHANNEL = "yunx/legacy_crypto"
        private const val PREFIX = "yunx:v1"
        private const val KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "yunx.account.credentials.v1"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_TAG_BITS = 128
    }
}
