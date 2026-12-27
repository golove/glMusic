package com.golove.glmusic.network

import android.media.MediaMetadataRetriever
import com.golove.glmusic.model.CustomUnblockSourceConfig
import com.golove.glmusic.model.SongPlayInfo
import com.golove.glmusic.model.SoundQuality
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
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
import java.net.URI
import java.net.URLEncoder
import java.nio.charset.StandardCharsets
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.math.abs

object UnblockMatchingHelper {
    val negativeKeywords: List<String> = listOf(
        "翻唱", "cover", "伴奏", "伴奏带", "伴奏版", "ktv",
        "片段", "试听", "截取", "剪辑", "原声带",
        "dj", "慢摇", "电音", "remix",
        "3d", "环绕", "变速", "变调", "降调", "升调",
        "女声版", "男声版", "儿童版", "纯音乐", "铃声", "抖音"
    )

    private val artistSplitRegex = Regex("""[/,、&]""")

    fun cleanText(text: String): String {
        val out = StringBuilder(text.length)
        var parenDepth = 0
        for (ch in text) {
            when (ch) {
                '(', '（', '[', '【', '{', '<', '《' -> parenDepth++
                ')', '）', ']', '】', '}', '>', '》' -> if (parenDepth > 0) parenDepth--
                else -> if (parenDepth == 0 && ch.isLetterOrDigit()) {
                    out.append(ch.lowercaseChar())
                }
            }
        }
        return out.toString()
    }

    fun hasNegativeKeyword(text: String): Boolean {
        val lower = text.lowercase()
        return negativeKeywords.any { lower.contains(it) }
    }

    fun isMatch(
        candidateTitle: String,
        candidateArtist: String,
        candidateDurationSec: Int,
        targetTitle: String,
        targetArtist: String,
        targetDurationSec: Int
    ): Boolean {
        // 1. Reject covers, instrumentals, DJ remixes, and short clips
        if (hasNegativeKeyword(candidateTitle) || hasNegativeKeyword(candidateArtist)) {
            return false
        }

        // 2. Artist verification (supports multi-artist strings separated by / , 、 &)
        val candArtistClean = cleanText(candidateArtist)
        val targetArtistClean = cleanText(targetArtist)
        if (targetArtistClean.isNotEmpty() && candArtistClean.isNotEmpty()) {
            val directOverlap = candArtistClean.contains(targetArtistClean) ||
                targetArtistClean.contains(candArtistClean)
            if (!directOverlap) {
                val targetParts = targetArtist.split(artistSplitRegex)
                    .map(::cleanText)
                    .filter { it.isNotEmpty() }
                val partOverlap = targetParts.any { part ->
                    candArtistClean.contains(part) || part.contains(candArtistClean)
                }
                if (!partOverlap) return false
            }
        }

        // 3. Title verification
        val candTitleClean = cleanText(candidateTitle)
        val targetTitleClean = cleanText(targetTitle)
        if (targetTitleClean.isNotEmpty() && candTitleClean.isNotEmpty()) {
            if (candTitleClean != targetTitleClean &&
                !candTitleClean.startsWith(targetTitleClean) &&
                !targetTitleClean.startsWith(candTitleClean)
            ) {
                return false
            }
        }

        // 4. Duration verification (within ±12s tolerance)
        if (targetDurationSec > 0 && candidateDurationSec > 0) {
            if (abs(candidateDurationSec - targetDurationSec) > 12) {
                return false
            }
        }

        return true
    }
}

data class UnblockResult(
    val url: String,
    val quality: String,
    val platform: String
)

interface UnblockSource {
    val name: String
    suspend fun match(
        id: Long,
        title: String?,
        artist: String?,
        durationSec: Int,
        quality: String
    ): UnblockResult?
}

internal object UnblockHttpSupport {
    val json = Json { ignoreUnknownKeys = true; isLenient = true }
    val jsonMediaType = "application/json; charset=utf-8".toMediaType()

    val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(4, TimeUnit.SECONDS)
        .readTimeout(5, TimeUnit.SECONDS)
        .writeTimeout(4, TimeUnit.SECONDS)
        .followRedirects(true)
        .followSslRedirects(true)
        .build()

    data class HttpResult(
        val statusCode: Int,
        val finalUrl: String,
        val body: String
    )

    suspend fun execute(request: Request): HttpResult? = withContext(Dispatchers.IO) {
        runCatching {
            suspendCancellableCoroutine { continuation ->
                val call = client.newCall(request)
                continuation.invokeOnCancellation { call.cancel() }
                call.enqueue(object : Callback {
                    override fun onFailure(call: Call, e: IOException) {
                        if (continuation.isActive) continuation.resumeWithException(e)
                    }

                    override fun onResponse(call: Call, response: Response) {
                        response.use { resp ->
                            val text = resp.body?.string().orEmpty()
                            if (continuation.isActive) {
                                continuation.resume(
                                    HttpResult(
                                        statusCode = resp.code,
                                        finalUrl = resp.request.url.toString(),
                                        body = text
                                    )
                                )
                            }
                        }
                    }
                })
            }
        }.getOrNull()
    }

    fun encodeQuery(value: String): String =
        URLEncoder.encode(value, StandardCharsets.UTF_8.name()).replace("+", "%20")

    fun parseJsonObject(raw: String): JsonObject? = runCatching {
        json.parseToJsonElement(raw).jsonObject
    }.getOrNull()

    fun JsonObject.str(key: String): String? =
        (this[key] as? JsonPrimitive)?.takeIf { it.isString || it.content != "null" }?.content

    fun JsonObject.intVal(key: String): Int? {
        val prim = this[key] as? JsonPrimitive ?: return null
        return prim.intOrNull ?: prim.content.trim().toDoubleOrNull()?.toInt()
    }
}

class CustomHttpUnblockSource(
    private val config: CustomUnblockSourceConfig
) : UnblockSource {
    override val name: String get() = config.name

    override suspend fun match(
        id: Long,
        title: String?,
        artist: String?,
        durationSec: Int,
        quality: String
    ): UnblockResult? {
        val base = config.baseURL.trim()
        if (base.isEmpty()) return null
        val template = config.urlTemplate?.trim()?.takeIf { it.isNotEmpty() }
            ?: "{baseURL}?types=url&id={id}&br={quality}"

        val urlStr = template
            .replace("{id}", id.toString())
            .replace("{quality}", quality)
            .replace("{br}", quality)
            .replace("{baseURL}", base)

        val request = Request.Builder()
            .url(urlStr)
            .get()
            .header("User-Agent", "Mozilla/5.0 (Linux; Android 14)")
            .build()

        val resp = UnblockHttpSupport.execute(request) ?: return null
        if (resp.statusCode !in 200..299) return null

        val jsonObj = UnblockHttpSupport.parseJsonObject(resp.body)
        if (jsonObj != null) {
            val proxyUrl = with(UnblockHttpSupport) { jsonObj.str("proxyUrl") }
                ?: with(UnblockHttpSupport) { (jsonObj["data"] as? JsonObject)?.str("proxyUrl") }
            val url = proxyUrl?.takeIf { it.startsWith("http") }
                ?: with(UnblockHttpSupport) { jsonObj.str("url") }
                ?: with(UnblockHttpSupport) { (jsonObj["data"] as? JsonPrimitive)?.content }
                ?: with(UnblockHttpSupport) { (jsonObj["data"] as? JsonObject)?.str("url") }
            if (!url.isNullOrBlank() && (url.startsWith("http://") || url.startsWith("https://"))) {
                return UnblockResult(url = url, quality = quality, platform = name)
            }
            return null
        }

        val trimmed = resp.body.trim()
        if (trimmed.startsWith("http://") || trimmed.startsWith("https://")) {
            return UnblockResult(url = trimmed, quality = quality, platform = name)
        }
        return null
    }
}

class SmartKuwoUnblockSource(
    override val name: String = "酷我智能匹配"
) : UnblockSource {

    override suspend fun match(
        id: Long,
        title: String?,
        artist: String?,
        durationSec: Int,
        quality: String
    ): UnblockResult? {
        val trimmedTitle = title?.trim().orEmpty()
        if (trimmedTitle.isEmpty()) return null
        val trimmedArtist = artist?.trim().orEmpty()

        tryMatchOiapi(trimmedTitle, trimmedArtist, durationSec, quality)?.let { url ->
            return UnblockResult(url = url, quality = quality, platform = "$name(oiapi)")
        }

        tryMatchKuwoSearch(trimmedTitle, trimmedArtist, durationSec, quality)?.let { url ->
            return UnblockResult(url = url, quality = quality, platform = "$name(kw)")
        }

        return null
    }

    private suspend fun tryMatchOiapi(
        title: String,
        artist: String,
        expectedDurationSec: Int,
        quality: String
    ): String? {
        val keyword = "$title $artist".trim()
        val encodedKw = UnblockHttpSupport.encodeQuery(keyword)
        val br = when (quality.lowercase()) {
            "flac", "lossless", "hires", "999", "740" -> "1"
            "128", "128000", "standard" -> "7"
            else -> "5"
        }

        for (n in 1..5) {
            val url = "https://oiapi.net/api/Kuwo?msg=$encodedKw&n=$n&br=$br"
            val req = Request.Builder()
                .url(url)
                .get()
                .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64)")
                .build()
            val resp = UnblockHttpSupport.execute(req) ?: continue
            if (resp.statusCode !in 200..299) continue

            val jsonObj = UnblockHttpSupport.parseJsonObject(resp.body) ?: continue
            val dataObj = jsonObj["data"] as? JsonObject ?: continue

            val candSong = with(UnblockHttpSupport) { dataObj.str("song") }.orEmpty()
            val candSinger = with(UnblockHttpSupport) { dataObj.str("singer") }.orEmpty()
            val candTime = with(UnblockHttpSupport) { dataObj.intVal("time") } ?: 0

            if (!UnblockMatchingHelper.isMatch(
                    candidateTitle = candSong,
                    candidateArtist = candSinger,
                    candidateDurationSec = candTime,
                    targetTitle = title,
                    targetArtist = artist,
                    targetDurationSec = expectedDurationSec
                )
            ) {
                continue
            }

            val rawRid = with(UnblockHttpSupport) { dataObj.str("id") ?: dataObj.str("rid") }
            if (!rawRid.isNullOrBlank()) {
                resolveKuwoRID(rawRid, quality)?.let { return it }
            }

            val directUrl = with(UnblockHttpSupport) { dataObj.str("url") }
            if (!directUrl.isNullOrBlank() && (directUrl.startsWith("http://") || directUrl.startsWith("https://"))) {
                return directUrl
            }
        }
        return null
    }

    private suspend fun tryMatchKuwoSearch(
        title: String,
        artist: String,
        expectedDurationSec: Int,
        quality: String
    ): String? {
        val keyword = "$title $artist".trim()
        val encodedKw = UnblockHttpSupport.encodeQuery(keyword)
        val url = "http://search.kuwo.cn/r.s?client=kt&all=$encodedKw&pn=0&rn=12&ft=music&encoding=utf8&rformat=json"
        val req = Request.Builder()
            .url(url)
            .get()
            .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64)")
            .build()
        val resp = UnblockHttpSupport.execute(req) ?: return null
        if (resp.statusCode !in 200..299) return null

        val fixedJson = resp.body
            .replace("'", "\"")
            .replace("&nbsp;", " ")
            .replace("&apos;", "'")

        val jsonObj = UnblockHttpSupport.parseJsonObject(fixedJson) ?: return null
        val abslist = runCatching { jsonObj["abslist"]?.jsonArray }.getOrNull() ?: return null

        for (element in abslist) {
            val item = element as? JsonObject ?: continue
            val candSong = with(UnblockHttpSupport) { item.str("SONGNAME") }.orEmpty()
            val candSinger = with(UnblockHttpSupport) { item.str("ARTIST") }.orEmpty()
            val candTime = with(UnblockHttpSupport) { item.intVal("DURATION") } ?: 0

            if (!UnblockMatchingHelper.isMatch(
                    candidateTitle = candSong,
                    candidateArtist = candSinger,
                    candidateDurationSec = candTime,
                    targetTitle = title,
                    targetArtist = artist,
                    targetDurationSec = expectedDurationSec
                )
            ) {
                continue
            }

            val rid = with(UnblockHttpSupport) { item.str("MUSICRID") }
            if (!rid.isNullOrBlank()) {
                resolveKuwoRID(rid, quality)?.let { return it }
            }
        }
        return null
    }

    suspend fun resolveKuwoRID(rid: String, quality: String): String? {
        val cleanRid = rid.removePrefix("MUSIC_")
        val br = when (quality.lowercase()) {
            "flac", "lossless", "hires", "999", "740" -> "2000kflac"
            "128", "128000", "standard" -> "128kmp3"
            else -> "320kmp3"
        }

        // 1. Kuwo mobile APK conversion API
        val mobiUrl =
            "http://nmobi.kuwo.cn/mobi.s?f=web&user=0&source=kwplayerhd_ar_1.1.4.5_tianbao_T1A_qirui.apk&type=convert_url_with_sign&rid=$cleanRid&br=$br"
        val mobiReq = Request.Builder()
            .url(mobiUrl)
            .get()
            .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64)")
            .build()
        UnblockHttpSupport.execute(mobiReq)?.let { resp ->
            if (resp.statusCode in 200..299) {
                val jsonObj = UnblockHttpSupport.parseJsonObject(resp.body)
                val code = with(UnblockHttpSupport) { jsonObj?.intVal("code") }
                val playUrl = with(UnblockHttpSupport) { (jsonObj?.get("data") as? JsonObject)?.str("url") }
                if (code == 200 && !playUrl.isNullOrBlank() &&
                    (playUrl.startsWith("http://") || playUrl.startsWith("https://"))
                ) {
                    return playUrl
                }
            }
        }

        // 2. Kuwo anti.s conversion API
        val antiUrl =
            "http://antiserver.kuwo.cn/anti.s?type=convert_url&rid=MUSIC_$cleanRid&format=mp3&response=url"
        val antiReq = Request.Builder()
            .url(antiUrl)
            .get()
            .header("User-Agent", "Mozilla/5.0")
            .build()
        UnblockHttpSupport.execute(antiReq)?.let { resp ->
            if (resp.statusCode in 200..299) {
                val text = resp.body.trim()
                if (text.startsWith("http://") || text.startsWith("https://")) {
                    return text
                }
            }
        }

        // 3. Fallback resolver
        val q = when (quality.lowercase()) {
            "flac", "lossless", "hires", "999", "740" -> "flac"
            "128", "128000", "standard" -> "128k"
            else -> "320k"
        }
        val bodyJson = buildJsonObject {
            put("source", "kw")
            put("musicId", cleanRid)
            put("quality", q)
        }.toString()
        val fallbackReq = Request.Builder()
            .url("https://c.wwwweb.top/music/url")
            .post(bodyJson.toRequestBody(UnblockHttpSupport.jsonMediaType))
            .header("User-Agent", "Mozilla/5.0")
            .build()
        UnblockHttpSupport.execute(fallbackReq)?.let { resp ->
            val jsonObj = UnblockHttpSupport.parseJsonObject(resp.body)
            val code = with(UnblockHttpSupport) { jsonObj?.intVal("code") }
            val playUrl = with(UnblockHttpSupport) { jsonObj?.str("url") }
            if (code == 200 && !playUrl.isNullOrBlank() &&
                (playUrl.startsWith("http://") || playUrl.startsWith("https://"))
            ) {
                return playUrl
            }
        }

        return null
    }
}

class OuterCDNUnblockSource(
    override val name: String = "网易云外链探测"
) : UnblockSource {
    override suspend fun match(
        id: Long,
        title: String?,
        artist: String?,
        durationSec: Int,
        quality: String
    ): UnblockResult? {
        val url = "https://music.163.com/song/media/outer/url?id=$id.mp3"
        val req = Request.Builder()
            .url(url)
            .head()
            .header("User-Agent", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)")
            .build()
        val resp = UnblockHttpSupport.execute(req) ?: return null
        if (resp.statusCode in 200..299 && !resp.finalUrl.contains("/404")) {
            return UnblockResult(url = resp.finalUrl, quality = "128", platform = name)
        }
        return null
    }
}

/**
 * 后端 /song/url/match 协议音源（内置七零喵，与 Mac 版 ServerUnblockSource(.match) 一致）
 */
class ServerMatchUnblockSource(
    override val name: String = "七零喵",
    private val serverUrl: String = BUILT_IN_QLM_URL
) : UnblockSource {
    override suspend fun match(
        id: Long,
        title: String?,
        artist: String?,
        durationSec: Int,
        quality: String
    ): UnblockResult? {
        val base = serverUrl.trim().trimEnd('/')
        if (base.isEmpty()) return null
        val url = "$base/song/url/match?id=$id"
        val req = Request.Builder()
            .url(url)
            .get()
            .header("User-Agent", "Mozilla/5.0 (Linux; Android 14)")
            .build()
        val resp = UnblockHttpSupport.execute(req) ?: return null
        if (resp.statusCode !in 200..299) return null
        val jsonObj = UnblockHttpSupport.parseJsonObject(resp.body) ?: return null
        val proxyUrl = with(UnblockHttpSupport) { jsonObj.str("proxyUrl") }
            ?: with(UnblockHttpSupport) { (jsonObj["data"] as? JsonObject)?.str("proxyUrl") }
        val dataUrl = with(UnblockHttpSupport) { jsonObj.str("data") }
            ?: with(UnblockHttpSupport) { (jsonObj["data"] as? JsonObject)?.str("url") }
            ?: with(UnblockHttpSupport) { jsonObj.str("url") }
        val finalUrl = proxyUrl?.takeIf { it.isNotBlank() } ?: dataUrl.orEmpty()
        if (finalUrl.startsWith("http://") || finalUrl.startsWith("https://")) {
            return UnblockResult(url = finalUrl, quality = quality, platform = name)
        }
        return null
    }

    companion object {
        const val BUILT_IN_QLM_URL = "https://api.qlm.org.cn"
    }
}

class GDStudioUnblockSource(
    override val name: String = "GD音乐台"
) : UnblockSource {
    override suspend fun match(
        id: Long,
        title: String?,
        artist: String?,
        durationSec: Int,
        quality: String
    ): UnblockResult? {
        val br = if (quality.endsWith("000")) quality.dropLast(3) else quality
        val url = "https://music-api.gdstudio.xyz/api.php?types=url&id=$id&br=$br"
        val req = Request.Builder()
            .url(url)
            .get()
            .header("User-Agent", "Mozilla/5.0 (Linux; Android 14)")
            .build()
        val resp = UnblockHttpSupport.execute(req) ?: return null
        val jsonObj = UnblockHttpSupport.parseJsonObject(resp.body) ?: return null
        val proxyUrl = with(UnblockHttpSupport) { jsonObj.str("proxyUrl") }
            ?: with(UnblockHttpSupport) { (jsonObj["data"] as? JsonObject)?.str("proxyUrl") }
        val rawUrl = with(UnblockHttpSupport) { jsonObj.str("url") }
        val finalUrl = proxyUrl?.takeIf { it.isNotBlank() } ?: rawUrl.orEmpty()
        if (finalUrl.startsWith("http://") || finalUrl.startsWith("https://")) {
            return UnblockResult(url = finalUrl, quality = quality, platform = name)
        }
        return null
    }
}

/**
 * 换源链接合法性与时长校验（与 Mac 版 NetworkAPI.isPlayableRemoteURL / isFullLength / normalizeAudioURL 对齐）
 */
object UnblockUrlVerifier {
    fun isPlayableRemoteUrl(raw: String): Boolean {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return false
        return runCatching {
            val uri = URI(trimmed)
            val scheme = uri.scheme?.lowercase()
            (scheme == "http" || scheme == "https") && !uri.host.isNullOrBlank()
        }.getOrDefault(false)
    }

    fun normalizeAudioUrl(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return trimmed
        return runCatching {
            val uri = URI(trimmed)
            val scheme = uri.scheme?.lowercase()
            val host = uri.host?.lowercase().orEmpty()
            if (scheme == "http" && (host.endsWith(".music.126.net") || host == "music.126.net")) {
                "https://" + trimmed.removePrefix("http://")
            } else {
                trimmed
            }
        }.getOrDefault(trimmed)
    }

    /**
     * 换源链接时长校验：明显短于歌曲时长（< 80%）判定为试听片段；读不到时长则放行
     */
    suspend fun isFullLength(urlString: String, expectedDurationSec: Int): Boolean {
        if (expectedDurationSec <= 60) return true
        if (!isPlayableRemoteUrl(urlString)) return false
        return withTimeoutOrNull(4_500L) {
            withContext(Dispatchers.IO) {
                val retriever = MediaMetadataRetriever()
                try {
                    retriever.setDataSource(
                        urlString,
                        mapOf("User-Agent" to "Mozilla/5.0 (Linux; Android 14)")
                    )
                    val durationMs = retriever
                        .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                        ?.toLongOrNull()
                    if (durationMs == null || durationMs <= 0L) {
                        true
                    } else {
                        (durationMs / 1000.0) >= expectedDurationSec * 0.8
                    }
                } catch (_: Throwable) {
                    // 读不到时长则放行（与 Mac 版 AVURLAsset 兜底一致）
                    true
                } finally {
                    runCatching { retriever.release() }
                }
            }
        } ?: true
    }
}

class UnblockManager(
    private val cacheTtlMs: Long = 300_000L,
    private val urlValidator: suspend (url: String, expectedDurationSec: Int) -> Boolean = { url, dur ->
        UnblockUrlVerifier.isPlayableRemoteUrl(url) && UnblockUrlVerifier.isFullLength(url, dur)
    }
) {
    private data class CachedEntry(
        val info: SongPlayInfo,
        val cachedAtMs: Long
    )

    private val cache = ConcurrentHashMap<String, CachedEntry>()

    fun invalidate(songId: Long) {
        val prefix = "${songId}_"
        cache.keys.removeIf { it.startsWith(prefix) }
    }

    fun clearCache() {
        cache.clear()
    }

    fun buildSources(
        customSources: List<CustomUnblockSourceConfig>,
        qlmSourceEnabled: Boolean = true,
        gdSourceEnabled: Boolean = true,
        smartKuwoEnabled: Boolean = true
    ): List<UnblockSource> = buildList {
        customSources.filter { it.isEnabled }.forEach { add(CustomHttpUnblockSource(it)) }
        if (qlmSourceEnabled) {
            add(ServerMatchUnblockSource())
        }
        if (gdSourceEnabled) {
            add(GDStudioUnblockSource())
        }
        if (smartKuwoEnabled) {
            add(SmartKuwoUnblockSource())
            add(OuterCDNUnblockSource())
        }
    }

    /**
     * 按优先级尝试所有音源，validator 不通过（如试听片段或无效链接）则继续下一个（与 Mac 版 matchVerified 一致）
     */
    suspend fun matchVerified(
        sources: List<UnblockSource>,
        songId: Long,
        title: String?,
        artist: String?,
        durationSec: Int,
        quality: String
    ): UnblockResult? {
        for (source in sources) {
            val result = runCatching {
                source.match(
                    id = songId,
                    title = title,
                    artist = artist,
                    durationSec = durationSec,
                    quality = quality
                )
            }.getOrNull()

            if (result != null && result.url.isNotBlank() && urlValidator(result.url, durationSec)) {
                return result
            }
        }
        return null
    }

    suspend fun resolve(
        songId: Long,
        title: String?,
        artist: String?,
        durationSec: Int,
        preferredQuality: SoundQuality,
        customSources: List<CustomUnblockSourceConfig>,
        qlmSourceEnabled: Boolean = true,
        smartKuwoEnabled: Boolean = true,
        gdSourceEnabled: Boolean = true
    ): SongPlayInfo? {
        val now = System.currentTimeMillis()
        val cacheKey = "${songId}_${preferredQuality.rawValue}"
        val cached = cache[cacheKey]
        if (cached != null && now - cached.cachedAtMs < cacheTtlMs) {
            return cached.info
        }

        val sources = buildSources(
            customSources = customSources,
            qlmSourceEnabled = qlmSourceEnabled,
            gdSourceEnabled = gdSourceEnabled,
            smartKuwoEnabled = smartKuwoEnabled
        )
        if (sources.isEmpty()) return null

        for (quality in preferredQuality.targetUnblockQualities) {
            val result = matchVerified(
                sources = sources,
                songId = songId,
                title = title,
                artist = artist,
                durationSec = durationSec,
                quality = quality
            )
            if (result != null) {
                val info = SongPlayInfo(
                    url = UnblockUrlVerifier.normalizeAudioUrl(result.url),
                    isUnblocked = true,
                    sourcePlatform = result.platform,
                    isFreeTrial = false,
                    freeTrialSeconds = null
                )
                cache[cacheKey] = CachedEntry(info = info, cachedAtMs = System.currentTimeMillis())
                return info
            }
        }
        return null
    }
}
