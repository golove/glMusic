package com.golove.glmusic

import com.golove.glmusic.network.NCMCrypto
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.charset.StandardCharsets
import java.util.Base64

class NCMCryptoTest {

    @Test
    fun weapiEncrypt_produces256LowercaseHexAndValidBase64Params() {
        val json = """{"id":123456,"csrf_token":""}"""
        val result = NCMCrypto.weapiEncrypt(json)

        assertEquals(256, result.encSecKey.length)
        assertTrue(result.encSecKey.all { it in '0'..'9' || it in 'a'..'f' })

        val decoded = Base64.getDecoder().decode(result.params)
        assertTrue(decoded.isNotEmpty())
        assertEquals(0, decoded.size % 16)
    }

    @Test
    fun weapiEncrypt_withKnownSecretKey_producesDeterministicDoubleAesAndRsa() {
        val json = """{"limit":12}"""
        val secretKey = "0123456789abcdef"
        val r1 = NCMCrypto.weapiEncrypt(json, secretKey = secretKey)
        val r2 = NCMCrypto.weapiEncrypt(json, secretKey = secretKey)

        assertEquals(r1.params, r2.params)
        assertEquals(r1.encSecKey, r2.encSecKey)

        // Verify reverse-decryption of params using secretKey then presetKey
        val cipherBytes2 = Base64.getDecoder().decode(r1.params)
        val cipher2 = javax.crypto.Cipher.getInstance("AES/CBC/PKCS5Padding")
        cipher2.init(
            javax.crypto.Cipher.DECRYPT_MODE,
            javax.crypto.spec.SecretKeySpec(secretKey.toByteArray(StandardCharsets.UTF_8), "AES"),
            javax.crypto.spec.IvParameterSpec(NCMCrypto.IV.toByteArray(StandardCharsets.UTF_8))
        )
        val firstBase64 = String(cipher2.doFinal(cipherBytes2), StandardCharsets.UTF_8)

        val cipherBytes1 = Base64.getDecoder().decode(firstBase64)
        val cipher1 = javax.crypto.Cipher.getInstance("AES/CBC/PKCS5Padding")
        cipher1.init(
            javax.crypto.Cipher.DECRYPT_MODE,
            javax.crypto.spec.SecretKeySpec(NCMCrypto.PRESET_KEY.toByteArray(StandardCharsets.UTF_8), "AES"),
            javax.crypto.spec.IvParameterSpec(NCMCrypto.IV.toByteArray(StandardCharsets.UTF_8))
        )
        val recoveredJson = String(cipher1.doFinal(cipherBytes1), StandardCharsets.UTF_8)
        assertEquals(json, recoveredJson)
    }

    @Test
    fun eapiEncryptAndDecrypt_roundTripsPayloadAndUppercaseHex() {
        val uri = "/api/v6/playlist/detail"
        val payload = """{"id":3778678,"n":100000,"s":8}"""

        val encryptedHex = NCMCrypto.eapiEncrypt(uri, payload)
        assertTrue(encryptedHex.isNotEmpty())
        assertEquals(0, encryptedHex.length % 32)
        assertTrue(encryptedHex.all { it in '0'..'9' || it in 'A'..'F' })

        val decrypted = NCMCrypto.eapiDecrypt(encryptedHex)
        val parts = decrypted.split(NCMCrypto.EAPI_SEPARATOR)
        assertEquals(3, parts.size)
        assertEquals(uri, parts[0])
        assertEquals(payload, parts[1])
        assertEquals(NCMCrypto.md5Hex("nobody${uri}use${payload}md5forencrypt"), parts[2])
    }

    @Test
    fun linuxapiEncrypt_producesUppercaseHexAndDecryptsToPayload() {
        val payload = """{"method":"POST","url":"https://music.163.com/api/song/detail","params":{"id":1}}"""
        val eparams = NCMCrypto.linuxapiEncrypt(payload)

        assertTrue(eparams.isNotEmpty())
        assertEquals(0, eparams.length % 32)
        assertTrue(eparams.all { it in '0'..'9' || it in 'A'..'F' })

        val decrypted = String(
            NCMCrypto.aesEcbDecrypt(
                NCMCrypto.hexToBytes(eparams),
                NCMCrypto.LINUXAPI_KEY.toByteArray(StandardCharsets.UTF_8)
            ),
            StandardCharsets.UTF_8
        )
        assertEquals(payload, decrypted)
    }

    @Test
    fun generateAnonymousUsername_producesValidBase64WithDeviceIdAndMd5() {
        val deviceId = "0123456789ABCDEF".repeat(3) + "ABCD"
        assertEquals(52, deviceId.length)

        val username = NCMCrypto.generateAnonymousUsername(deviceId)
        assertFalse(username.isEmpty())

        val decoded = String(Base64.getDecoder().decode(username), StandardCharsets.UTF_8)
        val parts = decoded.split(' ')
        assertEquals(2, parts.size)
        assertEquals(deviceId, parts[0])

        val md5Bytes = Base64.getDecoder().decode(parts[1])
        assertEquals(16, md5Bytes.size)
    }
}
