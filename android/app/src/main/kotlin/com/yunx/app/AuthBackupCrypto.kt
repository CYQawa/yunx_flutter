package com.yunx.app

import android.util.Base64
import java.io.ByteArrayOutputStream
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec

/**
 * 与 Kotlin 原版 AuthCrypto 保持一致的认证备份加解密。
 *
 * 文件内容是 Base64(ASCII magic + salt(16) + iv(12) + ciphertextAndTag)。
 * V2 使用 210000 次 PBKDF2，V1 兼容 10000 次。
 */
object AuthBackupCrypto {
    private const val MAGIC_V2 = "YUNX_AUTH_V2"
    private const val MAGIC_V1 = "YUNX_AUTH_V1"
    private const val ITERATIONS_V2 = 210000
    private const val ITERATIONS_V1 = 10000
    private const val SALT_LEN = 16
    private const val IV_LEN = 12
    private const val TAG_BITS = 128
    private const val KEY_BITS = 256

    fun encrypt(password: String, plain: ByteArray): String {
        val salt = ByteArray(SALT_LEN).also { SecureRandom().nextBytes(it) }
        val iv = ByteArray(IV_LEN).also { SecureRandom().nextBytes(it) }
        val key = derive(password, salt, ITERATIONS_V2)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key, GCMParameterSpec(TAG_BITS, iv))
        val encrypted = cipher.doFinal(plain)
        val output = ByteArrayOutputStream()
        output.write(MAGIC_V2.toByteArray(Charsets.US_ASCII))
        output.write(salt)
        output.write(iv)
        output.write(encrypted)
        return Base64.encodeToString(output.toByteArray(), Base64.NO_WRAP)
    }

    fun decrypt(password: String, base64: String): ByteArray {
        val raw = Base64.decode(base64.trim(), Base64.DEFAULT)
        val magicV2 = MAGIC_V2.toByteArray(Charsets.US_ASCII)
        val magicV1 = MAGIC_V1.toByteArray(Charsets.US_ASCII)
        val (magic, iterations) = when {
            raw.startsWith(magicV2) -> magicV2 to ITERATIONS_V2
            raw.startsWith(magicV1) -> magicV1 to ITERATIONS_V1
            else -> throw IllegalArgumentException("不是有效的 YunX 认证备份文件")
        }
        val offset = magic.size
        require(raw.size > offset + SALT_LEN + IV_LEN) { "认证备份文件已损坏" }
        val salt = raw.copyOfRange(offset, offset + SALT_LEN)
        val iv = raw.copyOfRange(offset + SALT_LEN, offset + SALT_LEN + IV_LEN)
        val cipherText = raw.copyOfRange(offset + SALT_LEN + IV_LEN, raw.size)
        val key = derive(password, salt, iterations)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, iv))
        return cipher.doFinal(cipherText)
    }

    private fun derive(password: String, salt: ByteArray, iterations: Int) =
        SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
            .generateSecret(PBEKeySpec(password.toCharArray(), salt, iterations, KEY_BITS))

    private fun ByteArray.startsWith(prefix: ByteArray): Boolean {
        if (size < prefix.size) return false
        for (i in prefix.indices) if (this[i] != prefix[i]) return false
        return true
    }
}
