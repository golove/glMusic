package com.golove.glmusic.network

import com.golove.glmusic.data.prefs.AppPreferences
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import okhttp3.Call
import okhttp3.Callback
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import java.io.IOException
import java.nio.charset.StandardCharsets
import java.security.SecureRandom
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

enum class CryptoMode {
    WEAPI,
    EAPI,
    LINUXAPI,
    API
}

data class APIResponse(
    val status: Int,
    val body: JsonObject,
    val cookies: List<String> = emptyList()
)

class NCMException(
    val code: Int,
    override val message: String,
    val body: JsonObject? = null
) : Exception(message)

class NCMClient(
    private val preferences: AppPreferences? = null,
    val httpClient: OkHttpClient = defaultHttpClient()
) {
    private val cookies = ConcurrentHashMap<String, String>()
    private val sessionMutex = Mutex()
    @Volatile
    private var cookiesLoadedFromPrefs = false

    private val sessionDeviceId: String = NCMCrypto.randomLowerHex(32)
    private val sessionWnmcid: String = generateWNMCID()
    private val fallbackNuid: String = NCMCrypto.randomLowerHex(32)
    private val fallbackNnid: String = "$fallbackNuid,${System.currentTimeMillis()}"

    var domain: String = MAIN_DOMAIN
    var apiDomain: String = API_DOMAIN

    fun currentCookies(): Map<String, String> = cookies.toMap()

    fun hasAuthCookie(): Boolean = !cookies["MUSIC_U"].isNullOrEmpty()

    suspend fun setCookie(cookieString: String) {
        val parsed = parseCookieString(cookieString)
        if (parsed.isNotEmpty()) {
            cookies.putAll(parsed)
        }
        cookiesLoadedFromPrefs = true
        persistCookies()
    }

    suspend fun clearCookies() {
        cookies.clear()
        cookiesLoadedFromPrefs = true
        preferences?.clearAuthCookie()
    }

    suspend fun ensureAnonymousSession() {
        loadCookiesIfNeeded()
        if (!cookies["MUSIC_U"].isNullOrEmpty() || !cookies["MUSIC_A"].isNullOrEmpty()) {
            return
        }
        sessionMutex.withLock {
            loadCookiesIfNeeded()
            if (!cookies["MUSIC_U"].isNullOrEmpty() || !cookies["MUSIC_A"].isNullOrEmpty()) {
                return
            }
            val username = NCMCrypto.generateAnonymousUsername()
            runCatching {
                request(
                    uri = "/api/register/anonimous",
                    data = mapOf("username" to username),
                    crypto = CryptoMode.WEAPI,
                    skipEnsureSession = true
                )
            }
        }
    }

    suspend fun request(
        uri: String,
        data: Map<String, Any?> = emptyMap(),
        crypto: CryptoMode = CryptoMode.EAPI,
        eR: Boolean? = null,
        skipEnsureSession: Boolean = false
    ): APIResponse {
        loadCookiesIfNeeded()
        if (!skipEnsureSession && uri != "/api/register/anonimous") {
            ensureAnonymousSession()
        }

        val (url, formParams) = buildRequestComponents(uri, data, crypto, eR)
        val encodedBody = urlEncodeForm(formParams)
        val requestBody = encodedBody.toRequestBody(FORM_MEDIA_TYPE)

        val requestBuilder = Request.Builder()
            .url(url)
            .post(requestBody)
            .header("Content-Type", "application/x-www-form-urlencoded")
            .header("User-Agent", chooseUserAgent(crypto))

        val cookieHeader = buildCookieHeader(uri)
        if (cookieHeader.isNotEmpty()) {
            requestBuilder.header("Cookie", cookieHeader)
        }
        if (crypto == CryptoMode.WEAPI) {
            requestBuilder.header("Referer", domain)
        }

        val response = executeCall(requestBuilder.build())
        val statusCode = response.code
        val rawBytes = response.bodyBytes
        val rawText = String(rawBytes, StandardCharsets.UTF_8)
        val setCookies = response.setCookieHeaders

        if (setCookies.isNotEmpty()) {
            updateCookiesFromSetCookieHeaders(setCookies)
        }

        var bodyJson = parseJsonObject(rawText)
        if (eR == true) {
            val trimmedHex = rawText.trim()
            if (trimmedHex.isNotEmpty()) {
                runCatching {
                    val decryptedText = NCMCrypto.eapiDecrypt(trimmedHex)
                    parseJsonObject(decryptedText)
                }.onSuccess { decryptedJson ->
                    if (decryptedJson.isNotEmpty()) {
                        bodyJson = decryptedJson
                    }
                }
            }
        }

        val normalizedStatus = normalizeStatusCode(statusCode, bodyJson)
        if (normalizedStatus != 200) {
            val businessCode = bodyJson["code"]?.jsonPrimitive?.intOrNull ?: normalizedStatus
            val msg = bodyJson["message"]?.jsonPrimitive?.content
                ?: bodyJson["msg"]?.jsonPrimitive?.content
                ?: "API 请求失败 ($businessCode)"
            throw NCMException(code = businessCode, message = msg, body = bodyJson)
        }

        return APIResponse(
            status = normalizedStatus,
            body = bodyJson,
            cookies = setCookies
        )
    }

    private suspend fun loadCookiesIfNeeded() {
        if (cookiesLoadedFromPrefs) return
        val prefCookie = preferences?.getAuthCookie().orEmpty()
        if (prefCookie.isNotBlank()) {
            cookies.putAll(parseCookieString(prefCookie))
        }
        cookiesLoadedFromPrefs = true
    }

    private suspend fun persistCookies() {
        val prefs = preferences ?: return
        val serialized = cookies.entries
            .filter { it.key.isNotBlank() && it.value.isNotEmpty() }
            .sortedBy { it.key }
            .joinToString("; ") { "${it.key}=${it.value}" }
        prefs.setAuthCookie(serialized)
    }

    private suspend fun updateCookiesFromSetCookieHeaders(setCookieHeaders: List<String>) {
        var changed = false
        for (header in setCookieHeaders) {
            val firstSegment = header.substringBefore(';').trim()
            val eqIdx = firstSegment.indexOf('=')
            if (eqIdx <= 0) continue
            val key = firstSegment.substring(0, eqIdx).trim()
            val value = firstSegment.substring(eqIdx + 1).trim()
            if (key.isNotEmpty()) {
                val prev = cookies.put(key, value)
                if (prev != value) changed = true
            }
        }
        if (changed) {
            persistCookies()
        }
    }

    private fun buildRequestComponents(
        uri: String,
        data: Map<String, Any?>,
        crypto: CryptoMode,
        eR: Boolean?
    ): Pair<String, Map<String, String>> = when (crypto) {
        CryptoMode.WEAPI -> {
            val rewritten = rewritePath(uri, CryptoMode.WEAPI)
            val jsonText = toJsonElement(data).toString()
            val encrypted = NCMCrypto.weapiEncrypt(jsonText)
            "$domain$rewritten" to mapOf(
                "params" to encrypted.params,
                "encSecKey" to encrypted.encSecKey
            )
        }

        CryptoMode.EAPI -> {
            val rewritten = rewritePath(uri, CryptoMode.EAPI)
            val csrf = cookies["__csrf"].orEmpty()
            val merged = LinkedHashMap<String, Any?>(data.size + 2)
            merged.putAll(data)
            merged["header"] = buildEapiHeader(csrf)
            if (eR == true) {
                merged["e_r"] = true
            }
            val jsonText = toJsonElement(merged).toString()
            val encryptedParams = NCMCrypto.eapiEncrypt(uri, jsonText)
            "$apiDomain$rewritten" to mapOf("params" to encryptedParams)
        }

        CryptoMode.LINUXAPI -> {
            val payload = linkedMapOf<String, Any?>(
                "method" to "POST",
                "url" to "$domain$uri",
                "params" to data
            )
            val jsonText = toJsonElement(payload).toString()
            val eparams = NCMCrypto.linuxapiEncrypt(jsonText)
            "$domain/api/linux/forward" to mapOf("eparams" to eparams)
        }

        CryptoMode.API -> {
            val plain = data.entries.associate { (k, v) -> k to (v?.toString() ?: "") }
            "$apiDomain$uri" to plain
        }
    }

    private fun buildCookieHeader(uri: String): String {
        val nuid = cookies["_ntes_nuid"] ?: fallbackNuid
        val nnid = cookies["_ntes_nnid"] ?: fallbackNnid

        val map = LinkedHashMap<String, String>(cookies)
        map["__remember_me"] = "true"
        map["ntes_kaola_ad"] = "1"
        map["_ntes_nuid"] = nuid
        map["_ntes_nnid"] = nnid
        map["WNMCID"] = cookies["WNMCID"] ?: sessionWnmcid
        map["WEVNSM"] = cookies["WEVNSM"] ?: "1.0.0"
        map["osver"] = cookies["osver"] ?: ANDROID_OSVER
        map["deviceId"] = cookies["deviceId"] ?: sessionDeviceId
        map["os"] = cookies["os"] ?: ANDROID_OS
        map["channel"] = cookies["channel"] ?: ANDROID_CHANNEL
        map["appver"] = cookies["appver"] ?: ANDROID_APPVER

        if (!uri.contains("login")) {
            map["NMTID"] = NCMCrypto.randomLowerHex(16)
        }
        if (!map.containsKey("MUSIC_U")) {
            map["MUSIC_A"] = map["MUSIC_A"].orEmpty()
        }

        return map.entries
            .filter { it.value.isNotEmpty() || it.key == "MUSIC_A" }
            .joinToString("; ") { "${it.key}=${it.value}" }
    }

    private fun buildEapiHeader(csrfToken: String): Map<String, String> {
        val epochSec = (System.currentTimeMillis() / 1000L).toString()
        val map = linkedMapOf(
            "osver" to (cookies["osver"] ?: ANDROID_OSVER),
            "deviceId" to (cookies["deviceId"] ?: sessionDeviceId),
            "os" to (cookies["os"] ?: ANDROID_OS),
            "appver" to (cookies["appver"] ?: ANDROID_APPVER),
            "versioncode" to (cookies["versioncode"] ?: "140"),
            "mobilename" to (cookies["mobilename"] ?: ""),
            "buildver" to (cookies["buildver"] ?: epochSec),
            "resolution" to (cookies["resolution"] ?: "1920x1080"),
            "__csrf" to csrfToken,
            "channel" to (cookies["channel"] ?: ANDROID_CHANNEL),
            "requestId" to generateRequestId()
        )
        val musicU = cookies["MUSIC_U"]
        val musicA = cookies["MUSIC_A"]
        if (!musicU.isNullOrEmpty()) {
            map["MUSIC_U"] = musicU
        }
        if (!musicA.isNullOrEmpty()) {
            map["MUSIC_A"] = musicA
        } else if (musicU.isNullOrEmpty()) {
            map["MUSIC_A"] = ""
        }
        return map
    }

    private fun chooseUserAgent(crypto: CryptoMode): String = when (crypto) {
        CryptoMode.WEAPI -> UA_WEAPI
        CryptoMode.LINUXAPI -> UA_LINUXAPI
        CryptoMode.EAPI, CryptoMode.API -> UA_EAPI_ANDROID
    }

    private data class RawHttpResponse(
        val code: Int,
        val bodyBytes: ByteArray,
        val setCookieHeaders: List<String>
    )

    private suspend fun executeCall(request: Request): RawHttpResponse = withContext(Dispatchers.IO) {
        suspendCancellableCoroutine { continuation ->
            val call = httpClient.newCall(request)
            continuation.invokeOnCancellation { call.cancel() }
            call.enqueue(object : Callback {
                override fun onFailure(call: Call, e: IOException) {
                    if (continuation.isActive) {
                        continuation.resumeWithException(
                            NCMException(-1, "网络请求失败: ${e.message ?: "IO 错误"}")
                        )
                    }
                }

                override fun onResponse(call: Call, response: Response) {
                    response.use { resp ->
                        val bytes = resp.body?.bytes() ?: ByteArray(0)
                        val setCookies = resp.headers("Set-Cookie")
                        if (continuation.isActive) {
                            continuation.resume(RawHttpResponse(resp.code, bytes, setCookies))
                        }
                    }
                }
            })
        }
    }

    companion object {
        const val MAIN_DOMAIN = "https://music.163.com"
        const val API_DOMAIN = "https://interface.music.163.com"

        private const val ANDROID_OS = "android"
        private const val ANDROID_APPVER = "8.20.20.231215173437"
        private const val ANDROID_OSVER = "14"
        private const val ANDROID_CHANNEL = "xiaomi"

        private const val UA_WEAPI =
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36 Edg/124.0.0.0"
        private const val UA_LINUXAPI =
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/60.0.3112.90 Safari/537.36"
        private const val UA_EAPI_ANDROID =
            "NeteaseMusic/9.1.65.240927161425(9001065);Dalvik/2.1.0 (Linux; U; Android 14; 23013RK75C Build/UKQ1.230804.001)"

        private val FORM_MEDIA_TYPE = "application/x-www-form-urlencoded".toMediaType()
        private val SPECIAL_STATUS_CODES = setOf(201, 302, 400, 502, 800, 801, 802, 803)
        private val random = SecureRandom()
        private val jsonParser = Json { ignoreUnknownKeys = true; isLenient = true }

        fun defaultHttpClient(): OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(15, TimeUnit.SECONDS)
            .writeTimeout(15, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .build()

        fun rewritePath(uri: String, crypto: CryptoMode): String = when (crypto) {
            CryptoMode.WEAPI -> if (uri.startsWith("/api/")) "/weapi/" + uri.removePrefix("/api/") else uri
            CryptoMode.EAPI -> if (uri.startsWith("/api/")) "/eapi/" + uri.removePrefix("/api/") else uri
            CryptoMode.LINUXAPI, CryptoMode.API -> uri
        }

        fun normalizeStatusCode(httpStatus: Int, body: JsonObject): Int {
            val bizCode = body["code"]?.jsonPrimitive?.intOrNull
            if (bizCode != null && bizCode in SPECIAL_STATUS_CODES) {
                return 200
            }
            if (httpStatus < 100 || httpStatus > 599) {
                return 400
            }
            return httpStatus
        }

        fun parseCookieString(raw: String): Map<String, String> {
            val result = LinkedHashMap<String, String>()
            for (part in raw.split(';')) {
                val trimmed = part.trim()
                val eqIdx = trimmed.indexOf('=')
                if (eqIdx <= 0) continue
                val key = trimmed.substring(0, eqIdx).trim()
                val value = trimmed.substring(eqIdx + 1).trim()
                if (key.isNotEmpty()) {
                    result[key] = value
                }
            }
            return result
        }

        fun urlEncodeForm(params: Map<String, String>): String =
            params.entries.joinToString("&") { (k, v) ->
                "${strictPercentEncode(k)}=${strictPercentEncode(v)}"
            }

        /**
         * Percent-encodes UTF-8 bytes leaving only RFC 3986 unreserved characters `[A-Za-z0-9\-._~]` unencoded.
         */
        fun strictPercentEncode(value: String): String {
            val bytes = value.toByteArray(StandardCharsets.UTF_8)
            val sb = StringBuilder(bytes.size)
            val hex = "0123456789ABCDEF"
            for (b in bytes) {
                val c = b.toInt() and 0xFF
                val isUnreserved = (c in 'A'.code..'Z'.code) ||
                    (c in 'a'.code..'z'.code) ||
                    (c in '0'.code..'9'.code) ||
                    c == '-'.code || c == '.'.code || c == '_'.code || c == '~'.code
                if (isUnreserved) {
                    sb.append(c.toChar())
                } else {
                    sb.append('%')
                    sb.append(hex[(c ushr 4) and 0x0F])
                    sb.append(hex[c and 0x0F])
                }
            }
            return sb.toString()
        }

        private fun parseJsonObject(raw: String): JsonObject = runCatching {
            val element = jsonParser.parseToJsonElement(raw)
            if (element is JsonObject) element else buildJsonObject { put("_raw", raw) }
        }.getOrElse {
            buildJsonObject { put("_raw", raw) }
        }

        private fun generateWNMCID(): String {
            val letters = "abcdefghijklmnopqrstuvwxyz"
            val prefix = buildString(6) {
                repeat(6) { append(letters[random.nextInt(letters.length)]) }
            }
            return "$prefix.${System.currentTimeMillis()}.01.0"
        }

        private fun generateRequestId(): String {
            val suffix = random.nextInt(1000).toString().padStart(3, '0')
            return "${System.currentTimeMillis()}_$suffix"
        }

        private fun toJsonElement(value: Any?): JsonElement = when (value) {
            null -> JsonNull
            is JsonElement -> value
            is Boolean -> JsonPrimitive(value)
            is Number -> JsonPrimitive(value)
            is String -> JsonPrimitive(value)
            is Map<*, *> -> JsonObject(
                value.entries.associate { (k, v) -> k.toString() to toJsonElement(v) }
            )
            is Iterable<*> -> JsonArray(value.map { toJsonElement(it) })
            is Array<*> -> JsonArray(value.map { toJsonElement(it) })
            else -> JsonPrimitive(value.toString())
        }
    }
}
