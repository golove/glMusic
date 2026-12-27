package com.golove.glmusic.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.model.PlaybackMode
import com.golove.glmusic.player.PlayerUiState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.io.FileOutputStream
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.concurrent.TimeUnit

@Serializable
data class WidgetTrackPreview(
    val queueIndex: Int,
    val title: String,
    val artist: String
)

@Serializable
data class WidgetSnapshot(
    val songId: Long? = null,
    val title: String = DEFAULT_TITLE,
    val artist: String = DEFAULT_ARTIST,
    val album: String = "",
    val isPlaying: Boolean = false,
    val sourceLabel: String? = null,
    val coverPath: String? = null,
    val upNext: List<WidgetTrackPreview> = emptyList(),
    val updatedAtMs: Long = 0L
) {
    companion object {
        const val DEFAULT_TITLE = "glMusic"
        const val DEFAULT_ARTIST = "暂无正在播放的歌曲"
        private const val MAX_UP_NEXT = 3

        fun fromPlayerState(
            state: PlayerUiState,
            coverPath: String?,
            updatedAtMs: Long = System.currentTimeMillis()
        ): WidgetSnapshot {
            val song = state.currentSong ?: return WidgetSnapshot(
                songId = null,
                title = DEFAULT_TITLE,
                artist = DEFAULT_ARTIST,
                album = "",
                isPlaying = false,
                sourceLabel = null,
                coverPath = null,
                upNext = emptyList(),
                updatedAtMs = updatedAtMs
            )

            val upNext = extractUpNext(
                queue = state.queue,
                currentIndex = state.currentIndex,
                playbackMode = state.playbackMode
            )

            return WidgetSnapshot(
                songId = song.id,
                title = song.name.ifBlank { DEFAULT_TITLE },
                artist = song.artistsText.ifBlank { "未知歌手" },
                album = song.albumName,
                isPlaying = state.isPlaying,
                sourceLabel = state.playSourceLabel?.takeIf { it.isNotBlank() },
                coverPath = coverPath?.takeIf { it.isNotBlank() },
                upNext = upNext,
                updatedAtMs = updatedAtMs
            )
        }

        private fun extractUpNext(
            queue: List<NCMSong>,
            currentIndex: Int,
            playbackMode: PlaybackMode
        ): List<WidgetTrackPreview> {
            if (queue.size <= 1 || currentIndex !in queue.indices) return emptyList()

            val indices = when (playbackMode) {
                PlaybackMode.REPEAT_ALL -> {
                    val count = minOf(MAX_UP_NEXT, queue.size - 1)
                    (1..count).map { offset -> (currentIndex + offset) % queue.size }
                }

                PlaybackMode.REPEAT_ONE, PlaybackMode.SHUFFLE -> {
                    ((currentIndex + 1) until queue.size).take(MAX_UP_NEXT)
                }
            }

            return indices.map { idx ->
                val track = queue[idx]
                WidgetTrackPreview(
                    queueIndex = idx,
                    title = track.name.ifBlank { DEFAULT_TITLE },
                    artist = track.artistsText.ifBlank { "未知歌手" }
                )
            }
        }
    }
}

class WidgetStateStore(
    private val context: Context,
    private val httpClient: OkHttpClient = defaultCoverHttpClient()
) {
    private val fileLock = Any()
    private val snapshotFile = File(context.filesDir, SNAPSHOT_FILE_NAME)
    private val coverFile = File(context.filesDir, COVER_FILE_NAME)

    private val _snapshotFlow = MutableStateFlow(WidgetSnapshot())
    val snapshotFlow: StateFlow<WidgetSnapshot> = _snapshotFlow.asStateFlow()

    @Volatile
    private var hasLoadedOnce = false

    fun hasSnapshot(): Boolean = snapshotFile.exists()

    fun loadSnapshot(): WidgetSnapshot {
        val loaded = synchronized(fileLock) {
            if (!snapshotFile.exists()) {
                WidgetSnapshot()
            } else {
                runCatching {
                    val raw = snapshotFile.readText(Charsets.UTF_8)
                    json.decodeFromString<WidgetSnapshot>(raw)
                }.getOrDefault(WidgetSnapshot())
            }
        }
        hasLoadedOnce = true
        _snapshotFlow.value = loaded
        return loaded
    }

    fun ensureLoaded(): WidgetSnapshot {
        return if (hasLoadedOnce) _snapshotFlow.value else loadSnapshot()
    }

    fun saveSnapshot(snapshot: WidgetSnapshot) {
        synchronized(fileLock) {
            val parent = snapshotFile.parentFile
            if (parent != null && !parent.exists()) {
                parent.mkdirs()
            }
            val tmpFile = File(context.filesDir, "$SNAPSHOT_FILE_NAME.tmp")
            tmpFile.writeText(json.encodeToString(snapshot), Charsets.UTF_8)
            atomicReplace(tmpFile, snapshotFile)
        }
        hasLoadedOnce = true
        _snapshotFlow.value = snapshot
    }

    suspend fun cacheCoverForSong(song: NCMSong): String? = withContext(Dispatchers.IO) {
        val rawBytes = fetchCoverBytes(song)
        if (rawBytes == null || rawBytes.isEmpty()) {
            clearCover()
            return@withContext null
        }

        val squareBitmap = decodeSquareCoverBitmap(rawBytes, MAX_COVER_SIZE_PX)
        if (squareBitmap == null) {
            clearCover()
            return@withContext null
        }

        try {
            synchronized(fileLock) {
                val parent = coverFile.parentFile
                if (parent != null && !parent.exists()) {
                    parent.mkdirs()
                }
                val tmpFile = File(context.filesDir, "$COVER_FILE_NAME.tmp")
                FileOutputStream(tmpFile).use { fos ->
                    squareBitmap.compress(Bitmap.CompressFormat.JPEG, COVER_JPEG_QUALITY, fos)
                    fos.fd.sync()
                }
                atomicReplace(tmpFile, coverFile)
            }
            coverFile.absolutePath
        } catch (_: Throwable) {
            null
        } finally {
            squareBitmap.recycle()
        }
    }

    fun loadCoverBitmap(coverPath: String?): Bitmap? {
        if (coverPath.isNullOrBlank()) return null
        val target = File(coverPath)
        if (!target.exists() || !target.isFile) return null
        return synchronized(fileLock) {
            runCatching {
                BitmapFactory.decodeFile(target.absolutePath)
            }.getOrNull()
        }
    }

    fun clearCover() {
        synchronized(fileLock) {
            if (coverFile.exists()) {
                coverFile.delete()
            }
        }
    }

    private fun fetchCoverBytes(song: NCMSong): ByteArray? {
        val coverUrl = song.thumbnailUrl(MAX_COVER_SIZE_PX) ?: song.artworkLargeUrl
        if (!coverUrl.isNullOrBlank()) {
            val downloaded = runCatching {
                val request = Request.Builder().url(coverUrl).get().build()
                httpClient.newCall(request).execute().use { response ->
                    if (response.isSuccessful) response.body?.bytes() else null
                }
            }.getOrNull()
            if (downloaded != null && downloaded.isNotEmpty()) {
                return downloaded
            }
        }

        val localUriStr = song.localUri
        if (!localUriStr.isNullOrBlank()) {
            return extractLocalArtworkBytes(localUriStr)
        }
        return null
    }

    private fun extractLocalArtworkBytes(localUriStr: String): ByteArray? {
        val retriever = MediaMetadataRetriever()
        return try {
            if (localUriStr.startsWith("content://") || localUriStr.startsWith("file://")) {
                retriever.setDataSource(context, Uri.parse(localUriStr))
            } else {
                retriever.setDataSource(localUriStr)
            }
            retriever.embeddedPicture
        } catch (_: Throwable) {
            null
        } finally {
            runCatching { retriever.release() }
        }
    }

    private fun decodeSquareCoverBitmap(bytes: ByteArray, maxSizePx: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        var sampleSize = 1
        val minDim = minOf(bounds.outWidth, bounds.outHeight)
        while (minDim / (sampleSize * 2) >= maxSizePx) {
            sampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, decodeOpts) ?: return null

        val side = minOf(decoded.width, decoded.height)
        val xOffset = (decoded.width - side) / 2
        val yOffset = (decoded.height - side) / 2
        val cropped = if (decoded.width == side && decoded.height == side) {
            decoded
        } else {
            Bitmap.createBitmap(decoded, xOffset, yOffset, side, side).also {
                if (it !== decoded) decoded.recycle()
            }
        }

        return if (cropped.width <= maxSizePx) {
            cropped
        } else {
            Bitmap.createScaledBitmap(cropped, maxSizePx, maxSizePx, true).also {
                if (it !== cropped) cropped.recycle()
            }
        }
    }

    private fun atomicReplace(source: File, target: File) {
        try {
            Files.move(
                source.toPath(),
                target.toPath(),
                StandardCopyOption.REPLACE_EXISTING,
                StandardCopyOption.ATOMIC_MOVE
            )
        } catch (_: Throwable) {
            if (!source.renameTo(target)) {
                source.copyTo(target, overwrite = true)
                source.delete()
            }
        }
    }

    companion object {
        const val SNAPSHOT_FILE_NAME = "widget_snapshot.json"
        const val COVER_FILE_NAME = "widget_cover.jpg"
        const val MAX_COVER_SIZE_PX = 256
        private const val COVER_JPEG_QUALITY = 88

        val json: Json = Json {
            ignoreUnknownKeys = true
            encodeDefaults = true
        }

        private fun defaultCoverHttpClient(): OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(8, TimeUnit.SECONDS)
            .readTimeout(10, TimeUnit.SECONDS)
            .build()
    }
}
