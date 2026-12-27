package com.golove.glmusic.data.repository

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import androidx.core.content.ContextCompat
import androidx.room.withTransaction
import com.golove.glmusic.data.local.CustomPlaylistEntity
import com.golove.glmusic.data.local.GlMusicDatabase
import com.golove.glmusic.data.local.LocalTrackEntity
import com.golove.glmusic.data.local.SavedAlbumEntity
import com.golove.glmusic.data.local.SavedOnlinePlaylistEntity
import com.golove.glmusic.data.local.SavedPlaylistSongEntity
import com.golove.glmusic.data.prefs.AppPreferences
import com.golove.glmusic.model.NCMAlbum
import com.golove.glmusic.model.NCMPlaylist
import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.network.NCMService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

class LibraryRepository(
    private val context: Context,
    private val database: GlMusicDatabase,
    private val preferences: AppPreferences,
    private val ncmService: NCMService
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val downloadSemaphore = Semaphore(MAX_CONCURRENT_DOWNLOADS)
    private val downloadClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(60, TimeUnit.SECONDS)
        .followRedirects(true)
        .followSslRedirects(true)
        .build()

    private val downloadedFileNames = ConcurrentHashMap<Long, String>()

    private val _downloadingIds = MutableStateFlow<Set<Long>>(emptySet())
    val downloadingIds: StateFlow<Set<Long>> = _downloadingIds.asStateFlow()

    private val _downloadedSongIds = MutableStateFlow<Set<Long>>(emptySet())
    val downloadedSongIds: StateFlow<Set<Long>> = _downloadedSongIds.asStateFlow()

    private val _downloadErrors = MutableStateFlow<Map<Long, String>>(emptyMap())
    val downloadErrors: StateFlow<Map<Long, String>> = _downloadErrors.asStateFlow()

    private val localMusicDir: File
        get() = File(context.filesDir, "LocalMusic").apply {
            if (!exists()) mkdirs()
        }

    val localTracksFlow: Flow<List<LocalTrackEntity>> = database.localTrackDao().observeAll()
    val deviceTracksFlow: Flow<List<LocalTrackEntity>> = database.localTrackDao().observeDeviceTracks()
    val downloadedTracksFlow: Flow<List<LocalTrackEntity>> = database.localTrackDao().observeDownloadedTracks()
    val customPlaylistsFlow: Flow<List<CustomPlaylistEntity>> = database.customPlaylistDao().observeAll()
    val savedOnlinePlaylistsFlow: Flow<List<SavedOnlinePlaylistEntity>> = database.savedOnlinePlaylistDao().observeAll()
    val savedAlbumsFlow: Flow<List<SavedAlbumEntity>> = database.savedAlbumDao().observeAll()
    val favoriteSongIdsFlow: Flow<Set<Long>> = database.customPlaylistDao().observeFavoriteSongIds().map { it.toSet() }

    init {
        scope.launch {
            database.ensureFavoritesPlaylistExists()
            loadPersistedDownloads()
        }
    }

    // MARK: - Favorites & Custom Playlists

    fun isFavoriteFlow(songId: Long): Flow<Boolean> =
        database.customPlaylistDao().observeIsFavorite(songId)

    fun observePlaylistSongs(playlistId: String): Flow<List<SavedPlaylistSongEntity>> =
        database.customPlaylistDao().observeSongs(playlistId)

    fun isOnlinePlaylistSavedFlow(playlistId: Long): Flow<Boolean> =
        database.savedOnlinePlaylistDao().observeIsSaved(playlistId)

    fun isAlbumSavedFlow(albumId: Long): Flow<Boolean> =
        database.savedAlbumDao().observeIsSaved(albumId)

    suspend fun toggleFavorite(song: NCMSong): Boolean = withContext(Dispatchers.IO) {
        val favorites = database.ensureFavoritesPlaylistExists()
        val dao = database.customPlaylistDao()
        val existing = dao.getSongInPlaylist(favorites.id, song.id)
        if (existing != null) {
            dao.deleteSong(favorites.id, song.id)
            dao.update(favorites.copy(updatedAtMs = System.currentTimeMillis()))
            false
        } else {
            val nextOrder = (dao.maxOrderIndex(favorites.id) ?: -1) + 1
            dao.insertSong(SavedPlaylistSongEntity.fromNCMSong(song, favorites.id, nextOrder))
            dao.update(favorites.copy(updatedAtMs = System.currentTimeMillis()))
            true
        }
    }

    suspend fun createCustomPlaylist(name: String, summary: String = ""): CustomPlaylistEntity =
        withContext(Dispatchers.IO) {
            database.ensureFavoritesPlaylistExists()
            val trimmed = name.trim().ifEmpty { "新建歌单" }
            val entity = CustomPlaylistEntity(
                id = UUID.randomUUID().toString(),
                name = trimmed,
                summary = summary.trim(),
                isFavorites = false
            )
            database.customPlaylistDao().insert(entity)
            entity
        }

    suspend fun deleteCustomPlaylist(playlistId: String) = withContext(Dispatchers.IO) {
        database.customPlaylistDao().deleteNonFavoritesById(playlistId)
    }

    suspend fun addSongToPlaylist(playlistId: String, song: NCMSong) = withContext(Dispatchers.IO) {
        val dao = database.customPlaylistDao()
        val playlist = dao.getById(playlistId) ?: return@withContext
        val existing = dao.getSongInPlaylist(playlistId, song.id)
        if (existing != null) return@withContext
        val nextOrder = (dao.maxOrderIndex(playlistId) ?: -1) + 1
        dao.insertSong(SavedPlaylistSongEntity.fromNCMSong(song, playlistId, nextOrder))
        dao.update(playlist.copy(updatedAtMs = System.currentTimeMillis()))
    }

    suspend fun removeSongFromPlaylist(playlistId: String, songId: Long) = withContext(Dispatchers.IO) {
        val dao = database.customPlaylistDao()
        val playlist = dao.getById(playlistId) ?: return@withContext
        dao.deleteSong(playlistId, songId)
        dao.update(playlist.copy(updatedAtMs = System.currentTimeMillis()))
    }

    suspend fun toggleSaveOnlinePlaylist(playlist: NCMPlaylist): Boolean = withContext(Dispatchers.IO) {
        val dao = database.savedOnlinePlaylistDao()
        val existing = dao.getById(playlist.id)
        if (existing != null) {
            dao.deleteById(playlist.id)
            false
        } else {
            dao.upsert(SavedOnlinePlaylistEntity.fromNCMPlaylist(playlist))
            true
        }
    }

    suspend fun toggleSaveAlbum(album: NCMAlbum): Boolean = withContext(Dispatchers.IO) {
        val dao = database.savedAlbumDao()
        val existing = dao.getById(album.id)
        if (existing != null) {
            dao.deleteById(album.id)
            false
        } else {
            dao.upsert(SavedAlbumEntity.fromNCMAlbum(album))
            true
        }
    }

    // MARK: - MediaStore Audio Scanner

    fun hasAudioReadPermission(ctx: Context = context): Boolean {
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return ContextCompat.checkSelfPermission(ctx, permission) == PackageManager.PERMISSION_GRANTED
    }

    suspend fun scanDeviceAudio(ctx: Context = context): List<LocalTrackEntity> = withContext(Dispatchers.IO) {
        if (!hasAudioReadPermission(ctx)) {
            return@withContext emptyList()
        }

        val scanned = mutableListOf<LocalTrackEntity>()
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.IS_MUSIC,
            MediaStore.Audio.Media.DATE_ADDED
        )
        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND ${MediaStore.Audio.Media.DURATION} > 1000"
        val sortOrder = "${MediaStore.Audio.Media.DATE_ADDED} DESC"

        runCatching {
            ctx.contentResolver.query(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                projection,
                selection,
                null,
                sortOrder
            )?.use { cursor ->
                val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
                val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
                val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
                val albumCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
                val albumIdCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
                val durationCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
                val dateAddedCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)

                val albumArtBase = Uri.parse("content://media/external/audio/albumart")
                while (cursor.moveToNext()) {
                    val mediaId = cursor.getLong(idCol)
                    val title = cursor.getString(titleCol)?.takeIf { it.isNotBlank() } ?: "未知曲目"
                    val rawArtist = cursor.getString(artistCol).orEmpty()
                    val artist = if (rawArtist.isBlank() || rawArtist == "<unknown>") "未知歌手" else rawArtist
                    val rawAlbum = cursor.getString(albumCol).orEmpty()
                    val album = if (rawAlbum == "<unknown>") "" else rawAlbum
                    val albumId = cursor.getLong(albumIdCol)
                    val durationMs = cursor.getLong(durationCol)
                    val addedAtMs = cursor.getLong(dateAddedCol) * 1000L

                    val contentUri = ContentUris.withAppendedId(
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                        mediaId
                    ).toString()
                    val artworkUri = if (albumId > 0L) {
                        ContentUris.withAppendedId(albumArtBase, albumId).toString()
                    } else {
                        null
                    }

                    scanned += LocalTrackEntity(
                        id = "ms-$mediaId",
                        title = title,
                        artist = artist,
                        album = album,
                        durationMs = durationMs,
                        contentUri = contentUri,
                        artworkUri = artworkUri,
                        addedAtMs = if (addedAtMs > 0L) addedAtMs else System.currentTimeMillis(),
                        sourceSongId = null,
                        downloadedQuality = null
                    )
                }
            }
        }

        database.withTransaction {
            database.localTrackDao().deleteAllScannedTracks()
            if (scanned.isNotEmpty()) {
                database.localTrackDao().upsertAll(scanned)
            }
        }
        scanned
    }

    // MARK: - Offline Download Manager

    fun getDownloadedFilePath(songId: Long): String? {
        if (songId <= 0L) return null
        val fileName = downloadedFileNames[songId] ?: return null
        val file = File(localMusicDir, fileName)
        return if (file.exists() && file.length() > 0L) file.absolutePath else null
    }

    fun downloadSong(song: NCMSong) {
        if (song.isLocal) return
        val songId = song.onlineSongId ?: song.id
        if (songId <= 0L) return
        if (getDownloadedFilePath(songId) != null) return
        if (_downloadingIds.value.contains(songId)) return

        _downloadErrors.update { it - songId }
        _downloadingIds.update { it + songId }

        scope.launch {
            try {
                downloadSemaphore.withPermit {
                    performDownload(song, songId)
                }
            } catch (t: Throwable) {
                _downloadErrors.update { it + (songId to (t.message ?: "下载失败")) }
            } finally {
                _downloadingIds.update { it - songId }
            }
        }
    }

    suspend fun deleteDownloadedSong(songId: Long) = withContext(Dispatchers.IO) {
        val fileName = downloadedFileNames.remove(songId)
        if (fileName != null) {
            File(localMusicDir, fileName).delete()
        }
        _downloadedSongIds.value = downloadedFileNames.keys.toSet()
        preferences.setDownloadedSongMap(downloadedFileNames.toMap())
        database.localTrackDao().deleteBySourceSongId(songId)
    }

    private suspend fun performDownload(song: NCMSong, songId: Long) {
        val quality = preferences.soundQualityFlow.first()
        val playInfo = ncmService.fetchSongPlayInfo(song, preferredQuality = quality)
            ?: throw IllegalStateException("未找到可用音源")
        if (playInfo.isFreeTrial) {
            throw IllegalStateException("仅获取到试听片段，请先登录 VIP 或启用解锁音源")
        }

        val request = Request.Builder()
            .url(playInfo.url)
            .get()
            .header("User-Agent", "Mozilla/5.0 (Linux; Android 14)")
            .build()

        val tempFile = File(localMusicDir, "${songId}_${UUID.randomUUID()}.tmp")
        var resolvedExt = "mp3"

        try {
            downloadClient.newCall(request).execute().use { response ->
                if (!response.isSuccessful) {
                    throw IllegalStateException("下载请求失败 (${response.code})")
                }
                val body = response.body ?: throw IllegalStateException("空音频响应")
                val contentType = response.header("Content-Type")
                resolvedExt = resolveAudioExtension(contentType, playInfo.url)

                body.byteStream().use { input ->
                    FileOutputStream(tempFile).use { output ->
                        val buffer = ByteArray(16 * 1024)
                        while (true) {
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                        }
                    }
                }
            }

            if (!tempFile.exists() || tempFile.length() == 0L) {
                throw IllegalStateException("下载文件为空")
            }

            val finalFileName = "${songId}_${UUID.randomUUID()}.$resolvedExt"
            val destFile = File(localMusicDir, finalFileName)
            if (!tempFile.renameTo(destFile)) {
                tempFile.copyTo(destFile, overwrite = true)
                tempFile.delete()
            }

            val oldFileName = downloadedFileNames.put(songId, finalFileName)
            if (oldFileName != null && oldFileName != finalFileName) {
                File(localMusicDir, oldFileName).delete()
            }

            preferences.setDownloadedSongMap(downloadedFileNames.toMap())
            _downloadedSongIds.value = downloadedFileNames.keys.toSet()

            database.localTrackDao().upsert(
                LocalTrackEntity(
                    id = "dl-$songId",
                    title = song.name,
                    artist = song.artistsText,
                    album = song.albumName,
                    durationMs = song.durationMs,
                    contentUri = destFile.absolutePath,
                    artworkUri = song.coverUrlString.takeIf { it.isNotBlank() },
                    addedAtMs = System.currentTimeMillis(),
                    sourceSongId = songId,
                    downloadedQuality = quality.label
                )
            )
        } catch (t: Throwable) {
            tempFile.delete()
            throw t
        }
    }

    private suspend fun loadPersistedDownloads() {
        val persisted = preferences.getDownloadedSongMap()
        val valid = mutableMapOf<Long, String>()
        for ((songId, fileName) in persisted) {
            val file = File(localMusicDir, fileName)
            if (file.exists() && file.length() > 0L) {
                valid[songId] = fileName
            }
        }
        // Also reconcile with Room downloaded tracks
        for (track in database.localTrackDao().getAllDownloaded()) {
            val sid = track.sourceSongId ?: continue
            val file = File(track.contentUri)
            if (file.exists() && file.length() > 0L && !valid.containsKey(sid)) {
                valid[sid] = file.name
            }
        }
        downloadedFileNames.clear()
        downloadedFileNames.putAll(valid)
        _downloadedSongIds.value = valid.keys.toSet()
        if (valid != persisted) {
            preferences.setDownloadedSongMap(valid)
        }
    }

    private fun resolveAudioExtension(mimeType: String?, sourceUrl: String): String {
        val mime = mimeType?.lowercase().orEmpty()
        return when {
            mime.contains("flac") -> "flac"
            mime.contains("mp4") || mime.contains("m4a") || mime.contains("aac") -> "m4a"
            mime.contains("ogg") || mime.contains("opus") -> "ogg"
            mime.contains("wav") -> "wav"
            else -> {
                val pathExt = sourceUrl.substringBefore('?').substringAfterLast('.', "").lowercase()
                if (pathExt in setOf("mp3", "flac", "m4a", "aac", "ogg", "wav")) pathExt else "mp3"
            }
        }
    }

    companion object {
        private const val MAX_CONCURRENT_DOWNLOADS = 2
    }
}
