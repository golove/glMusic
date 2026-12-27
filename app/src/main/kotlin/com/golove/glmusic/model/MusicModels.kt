package com.golove.glmusic.model

import kotlinx.serialization.Serializable
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import kotlin.math.max

object NCMFormatters {
    private val dateFormatter = ThreadLocal.withInitial {
        SimpleDateFormat("yyyy-MM-dd", Locale.US)
    }

    fun httpsUrl(raw: String?): String? {
        val trimmed = raw?.trim().orEmpty()
        if (trimmed.isEmpty()) return null
        return if (trimmed.startsWith("http://", ignoreCase = true)) {
            "https://" + trimmed.substring(7)
        } else {
            trimmed
        }
    }

    fun thumbnailUrl(raw: String?, size: Int = 400): String? {
        val secureUrl = httpsUrl(raw) ?: return null
        if (!secureUrl.contains("music.126.net", ignoreCase = true)) {
            return secureUrl
        }
        if (secureUrl.contains("param=", ignoreCase = true)) {
            return secureUrl
        }
        val separator = if (secureUrl.contains('?')) '&' else '?'
        return "$secureUrl${separator}param=${size}y${size}"
    }

    fun formatCount(count: Long): String = when {
        count >= 100_000_000L -> String.format(Locale.US, "%.1f亿", count / 100_000_000.0)
        count >= 10_000L -> "${count / 10_000L}万"
        else -> count.toString()
    }

    fun formatDuration(ms: Long): String {
        val totalSeconds = max(0L, ms / 1000L)
        val minutes = totalSeconds / 60L
        val seconds = totalSeconds % 60L
        return String.format(Locale.US, "%02d:%02d", minutes, seconds)
    }

    fun formatSeconds(seconds: Double): String {
        if (!seconds.isFinite() || seconds < 0.0) return "00:00"
        val total = seconds.toLong()
        return String.format(Locale.US, "%02d:%02d", total / 60L, total % 60L)
    }

    fun formatDate(ms: Long): String {
        if (ms <= 0L) return ""
        return dateFormatter.get()?.format(Date(ms)).orEmpty()
    }
}

data class NCMSong(
    val id: Long,
    val name: String,
    val artistsText: String,
    val primaryArtistId: Long? = null,
    val albumName: String = "",
    val albumId: Long = 0L,
    val coverUrlString: String = "",
    val durationMs: Long = 0L,
    val mvId: Long = 0L,
    val fee: Int = 0,
    val reason: String? = null,
    val localTrackId: String? = null,
    val localUri: String? = null,
    val sourceSongId: Long? = null
) {
    val isVIPOnly: Boolean
        get() = fee == 1 && localUri == null

    val isLocal: Boolean
        get() = localUri != null

    val onlineSongId: Long?
        get() = when {
            id > 0L -> id
            (sourceSongId ?: 0L) > 0L -> sourceSongId
            else -> null
        }

    val coverUrl: String?
        get() = thumbnailUrl(300)

    val artworkLargeUrl: String?
        get() = thumbnailUrl(800)

    val durationFormatted: String
        get() = NCMFormatters.formatDuration(durationMs)

    fun thumbnailUrl(size: Int): String? = NCMFormatters.thumbnailUrl(coverUrlString, size)
}

data class NCMBanner(
    val id: String,
    val imageUrlString: String,
    val typeTitle: String,
    val titleColor: String,
    val targetId: Long,
    val targetType: Int,
    val urlString: String? = null
) {
    val imageUrl: String?
        get() = NCMFormatters.httpsUrl(imageUrlString)
}

data class NCMPlaylist(
    val id: Long,
    val name: String,
    val coverUrlString: String,
    val playCount: Long,
    val trackCount: Int,
    val copywriter: String? = null,
    val description: String? = null,
    val creatorName: String? = null,
    val tags: List<String> = emptyList(),
    val updateFrequency: String? = null,
    val updateTimeMs: Long = 0L
) {
    val coverUrl: String?
        get() = NCMFormatters.thumbnailUrl(coverUrlString, 400)

    val coverLargeUrl: String?
        get() = NCMFormatters.thumbnailUrl(coverUrlString, 800)
}

data class NCMAlbum(
    val id: Long,
    val name: String,
    val artistId: Long? = null,
    val artistName: String = "",
    val coverUrlString: String = "",
    val publishTimeMs: Long = 0L,
    val size: Int = 0,
    val company: String? = null,
    val description: String? = null
) {
    val coverUrl: String?
        get() = NCMFormatters.thumbnailUrl(coverUrlString, 400)

    val coverLargeUrl: String?
        get() = NCMFormatters.thumbnailUrl(coverUrlString, 800)

    val publishDateText: String
        get() = NCMFormatters.formatDate(publishTimeMs)
}

data class NCMArtist(
    val id: Long,
    val name: String,
    val aliasText: String = "",
    val avatarUrlString: String = "",
    val albumSize: Int = 0,
    val musicSize: Int = 0,
    val mvSize: Int = 0
) {
    val avatarUrl: String?
        get() = NCMFormatters.thumbnailUrl(avatarUrlString, 300)
}

data class NCMToplist(
    val id: Long,
    val name: String,
    val coverUrlString: String,
    val playCount: Long,
    val trackCount: Int,
    val updateFrequency: String? = null,
    val description: String? = null,
    val previewTracks: List<Pair<String, String>> = emptyList(),
    val updateTimeMs: Long = 0L
) {
    val coverUrl: String?
        get() = NCMFormatters.thumbnailUrl(coverUrlString, 400)

    fun toPlaylist(): NCMPlaylist = NCMPlaylist(
        id = id,
        name = name,
        coverUrlString = coverUrlString,
        playCount = playCount,
        trackCount = trackCount,
        description = description,
        updateFrequency = updateFrequency,
        updateTimeMs = updateTimeMs
    )
}

data class PlaylistDetailResult(
    val playlist: NCMPlaylist?,
    val tracks: List<NCMSong>,
    val allTrackIds: List<Long>
)

data class PlaylistCategoryTag(
    val name: String,
    val category: Int,
    val isHot: Boolean = false
)

data class PlaylistCategoryGroup(
    val categoryId: Int,
    val title: String,
    val tags: List<PlaylistCategoryTag>
)

data class HotSearchItem(
    val rank: Int,
    val searchWord: String,
    val score: Int = 0,
    val content: String = "",
    val iconType: Int = 0
) {
    val isHot: Boolean get() = iconType == 1
    val isUp: Boolean get() = iconType == 5
}

data class SearchSuggestItem(
    val keyword: String,
    val category: String = "相关"
)

data class SearchResultPage<T>(
    val items: List<T>,
    val hasMore: Boolean,
    val total: Int = items.size
)

data class SongPlayInfo(
    val url: String,
    val isUnblocked: Boolean = false,
    val sourcePlatform: String? = null,
    val isFreeTrial: Boolean = false,
    val freeTrialSeconds: Int? = null
)

data class AccountProfile(
    val userId: Long,
    val nickname: String,
    val avatarUrlString: String,
    val vipType: Int
) {
    val isVIP: Boolean get() = vipType > 0
    val avatarUrl: String? get() = NCMFormatters.thumbnailUrl(avatarUrlString, 200)
}

sealed interface QRLoginStatus {
    data object Expired : QRLoginStatus
    data object WaitingForScan : QRLoginStatus
    data class WaitingForConfirm(val nickname: String?) : QRLoginStatus
    data class Succeeded(val cookie: String) : QRLoginStatus
}

enum class SoundQuality(
    val rawValue: String,
    val label: String,
    val brTag: String
) {
    STANDARD("standard", "标准", "128"),
    EXHIGH("exhigh", "极高", "320"),
    LOSSLESS("lossless", "无损", "flac"),
    HIRES("hires", "Hi-Res", "999");

    val targetUnblockQualities: List<String>
        get() = when (this) {
            STANDARD -> listOf("128", "320")
            EXHIGH -> listOf("320")
            LOSSLESS -> listOf("flac", "320")
            HIRES -> listOf("999", "320")
        }

    companion object {
        fun fromRaw(raw: String?): SoundQuality =
            entries.firstOrNull { it.rawValue.equals(raw, ignoreCase = true) } ?: EXHIGH
    }
}

enum class PlaybackMode(
    val rawValue: String,
    val title: String
) {
    REPEAT_ALL("repeatAll", "列表循环"),
    REPEAT_ONE("repeatOne", "单曲循环"),
    SHUFFLE("shuffle", "随机播放");

    fun next(): PlaybackMode = when (this) {
        REPEAT_ALL -> REPEAT_ONE
        REPEAT_ONE -> SHUFFLE
        SHUFFLE -> REPEAT_ALL
    }

    companion object {
        fun fromRaw(raw: String?): PlaybackMode =
            entries.firstOrNull { it.rawValue.equals(raw, ignoreCase = true) } ?: REPEAT_ALL
    }
}

@Serializable
data class CustomUnblockSourceConfig(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val baseURL: String,
    val urlTemplate: String? = null,
    val isEnabled: Boolean = true
)

data class NCMRawLyrics(
    val lrc: String,
    val tlyric: String? = null,
    val yrc: String? = null
) {
    val isEmpty: Boolean
        get() = lrc.trim().isEmpty() && yrc.isNullOrBlank()

    fun toParsedLyrics(): ParsedLyrics = LyricParser.parse(lrc = lrc, tlyric = tlyric, yrc = yrc)
}
