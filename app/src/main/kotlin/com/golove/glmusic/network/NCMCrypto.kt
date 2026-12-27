package com.golove.glmusic.network

import java.math.BigInteger
import java.nio.charset.StandardCharsets
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec

data class WeapiEncryptedParams(
    val params: String,
    val encSecKey: String
)

object NCMCrypto {
    const val PRESET_KEY = "0CoJUm6Qyw8W8jud"
    const val IV = "0102030405060708"
    const val BASE62 = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    const val EAPI_KEY = "e82ckenh8dichen8"
    const val EAPI_SEPARATOR = "-36cd479b6b5-"
    const val LINUXAPI_KEY = "rFgB&h#%2?^eDg:Q"
    const val ANON_XOR_KEY = "3go8&$8*3*3h0k(2)2"

    const val RSA_MODULUS_HEX =
        "e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b72515" +
            "2b3ab17a876aea8a5aa76d2e417629ec4ee341f56135fccf695280104e0312ec" +
            "bda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424d8" +
            "13cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7"

    private val rsaModulus = BigInteger(RSA_MODULUS_HEX, 16)
    private val rsaExponent = BigInteger.valueOf(65537L)
    private val secureRandom = SecureRandom()
    private val hexCharsLower = "0123456789abcdef".toCharArray()
    private val hexCharsUpper = "0123456789ABCDEF".toCharArray()

    fun weapiEncrypt(
        jsonText: String,
        secretKey: String = randomBase62(16)
    ): WeapiEncryptedParams {
        val presetKeyBytes = PRESET_KEY.toByteArray(StandardCharsets.UTF_8)
        val ivBytes = IV.toByteArray(StandardCharsets.UTF_8)
        val secretKeyBytes = secretKey.toByteArray(StandardCharsets.UTF_8)

        val firstEncrypted = aesCbcEncrypt(jsonText.toByteArray(StandardCharsets.UTF_8), presetKeyBytes, ivBytes)
        val firstBase64 = Base64.getEncoder().encodeToString(firstEncrypted)

        val secondEncrypted = aesCbcEncrypt(firstBase64.toByteArray(StandardCharsets.UTF_8), secretKeyBytes, ivBytes)
        val params = Base64.getEncoder().encodeToString(secondEncrypted)

        val reversedBytes = secretKey.reversed().toByteArray(StandardCharsets.UTF_8)
        val padded = ByteArray(128)
        val offset = 128 - reversedBytes.size.coerceAtMost(128)
        System.arraycopy(reversedBytes, 0, padded, offset, reversedBytes.size.coerceAtMost(128))

        val message = BigInteger(1, padded)
        val cipher = message.modPow(rsaExponent, rsaModulus)
        val encSecKey = cipher.toString(16).padStart(256, '0').lowercase()

        return WeapiEncryptedParams(params = params, encSecKey = encSecKey)
    }

    fun eapiEncrypt(originalUri: String, jsonText: String): String {
        val digest = md5Hex("nobody${originalUri}use${jsonText}md5forencrypt")
        val combined = "$originalUri$EAPI_SEPARATOR$jsonText$EAPI_SEPARATOR$digest"
        val encrypted = aesEcbEncrypt(
            combined.toByteArray(StandardCharsets.UTF_8),
            EAPI_KEY.toByteArray(StandardCharsets.UTF_8)
        )
        return bytesToHex(encrypted, uppercase = true)
    }

    fun eapiDecrypt(hexString: String): String {
        val cleanHex = hexString.trim()
        require(cleanHex.length % 2 == 0) { "EAPI hex length must be even" }
        val bytes = hexToBytes(cleanHex)
        val decrypted = aesEcbDecrypt(bytes, EAPI_KEY.toByteArray(StandardCharsets.UTF_8))
        return String(decrypted, StandardCharsets.UTF_8)
    }

    fun linuxapiEncrypt(jsonText: String): String {
        val encrypted = aesEcbEncrypt(
            jsonText.toByteArray(StandardCharsets.UTF_8),
            LINUXAPI_KEY.toByteArray(StandardCharsets.UTF_8)
        )
        return bytesToHex(encrypted, uppercase = true)
    }

    fun generateAnonymousUsername(deviceId: String = randomUpperHex(52)): String {
        val xorKeyBytes = ANON_XOR_KEY.toByteArray(StandardCharsets.US_ASCII)
        val deviceBytes = deviceId.toByteArray(StandardCharsets.US_ASCII)
        val xored = ByteArray(deviceBytes.size) { i ->
            (deviceBytes[i].toInt() xor xorKeyBytes[i % xorKeyBytes.size].toInt()).toByte()
        }
        val md5Digest = md5Bytes(xored)
        val md5Base64 = Base64.getEncoder().encodeToString(md5Digest)
        val combined = "$deviceId $md5Base64"
        return Base64.getEncoder().encodeToString(combined.toByteArray(StandardCharsets.UTF_8))
    }

    fun md5Bytes(input: ByteArray): ByteArray =
        MessageDigest.getInstance("MD5").digest(input)

    fun md5Hex(input: String): String =
        bytesToHex(md5Bytes(input.toByteArray(StandardCharsets.UTF_8)), uppercase = false)

    fun randomBase62(length: Int): String = buildString(length) {
        repeat(length) {
            append(BASE62[secureRandom.nextInt(BASE62.length)])
        }
    }

    fun randomLowerHex(length: Int): String = buildString(length) {
        repeat(length) {
            append(hexCharsLower[secureRandom.nextInt(16)])
        }
    }

    fun randomUpperHex(length: Int): String = buildString(length) {
        repeat(length) {
            append(hexCharsUpper[secureRandom.nextInt(16)])
        }
    }

    fun aesCbcEncrypt(data: ByteArray, key: ByteArray, iv: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), IvParameterSpec(iv))
        return cipher.doFinal(data)
    }

    fun aesEcbEncrypt(data: ByteArray, key: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/ECB/PKCS5Padding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"))
        return cipher.doFinal(data)
    }

    fun aesEcbDecrypt(data: ByteArray, key: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/ECB/PKCS5Padding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"))
        return cipher.doFinal(data)
    }

    fun bytesToHex(bytes: ByteArray, uppercase: Boolean): String {
        val table = if (uppercase) hexCharsUpper else hexCharsLower
        val out = CharArray(bytes.size * 2)
        for (i in bytes.indices) {
            val v = bytes[i].toInt() and 0xFF
            out[i * 2] = table[v ushr 4]
            out[i * 2 + 1] = table[v and 0x0F]
        }
        return String(out)
    }

    fun hexToBytes(hex: String): ByteArray {
        val len = hex.length
        val out = ByteArray(len / 2)
        var i = 0
        while (i < len) {
            val hi = Character.digit(hex[i], 16)
            val lo = Character.digit(hex[i + 1], 16)
            require(hi >= 0 && lo >= 0) { "Invalid hex character in EAPI response" }
            out[i / 2] = ((hi shl 4) or lo).toByte()
            i += 2
        }
        return out
    }
}
