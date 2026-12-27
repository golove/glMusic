package com.golove.glmusic.data.local

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.ForeignKey
import androidx.room.Index
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Update
import com.golove.glmusic.model.NCMAlbum
import com.golove.glmusic.model.NCMPlaylist
import com.golove.glmusic.model.NCMSong
import kotlinx.coroutines.flow.Flow
import java.nio.charset.StandardCharsets
import java.util.UUID
import kotlin.math.max

@Entity(tableName = "local_tracks")
data class LocalTrackEntity(
    @PrimaryKey val id: String,
    val title: String,
    val artist: String = "未知歌手",
    val album: String = "",
    val durationMs: Long = 0L,
    val contentUri: String,
    val artworkUri: String? = null,
    val addedAtMs: Long = System.currentTimeMillis(),
    val sourceSongId: Long? = null,
    val downloadedQuality: String? = null
) {
    fun stableSongId(): Long {
        var hash = -3750763034362895579L // 14695981039346656037UL as signed Long
        for (byte in id.toByteArray(StandardCharsets.UTF_8)) {
            hash = hash xor (byte.toLong() and 0xFFL)
            hash *= 1099511628211L
        }
        val positive = hash and 0x3FFF_FFFF_FFFF_FFFFL
        return -max(1L, positive)
    }

    fun toNCMSong(): NCMSong = NCMSong(
        id = sourceSongId?.takeIf { it > 0L } ?: stableSongId(),
        name = title,
        artistsText = artist.ifBlank { "未知歌手" },
        albumName = album,
        coverUrlString = artworkUri.orEmpty(),
        durationMs = durationMs,
        localTrackId = id,
        localUri = contentUri,
        sourceSongId = sourceSongId
    )
}

@Entity(tableName = "custom_playlists")
data class CustomPlaylistEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val name: String,
    val summary: String = "",
    val isFavorites: Boolean = false,
    val createdAtMs: Long = System.currentTimeMillis(),
    val updatedAtMs: Long = System.currentTimeMillis()
)

@Entity(
    tableName = "saved_playlist_songs",
    foreignKeys = [
        ForeignKey(
            entity = CustomPlaylistEntity::class,
            parentColumns = ["id"],
            childColumns = ["playlistId"],
            onDelete = ForeignKey.CASCADE
        )
    ],
    indices = [
        Index(value = ["playlistId"]),
        Index(value = ["playlistId", "songId"])
    ]
)
data class SavedPlaylistSongEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val playlistId: String,
    val songId: Long,
    val name: String,
    val artistsText: String,
    val albumName: String = "",
    val albumId: Long = 0L,
    val coverUrlString: String = "",
    val durationMs: Long = 0L,
    val orderIndex: Int = 0,
    val addedAtMs: Long = System.currentTimeMillis(),
    val localTrackId: String? = null,
    val localUri: String? = null,
    val sourceSongId: Long? = null
) {
    fun toNCMSong(): NCMSong = NCMSong(
        id = songId,
        name = name,
        artistsText = artistsText,
        albumName = albumName,
        albumId = albumId,
        coverUrlString = coverUrlString,
        durationMs = durationMs,
        localTrackId = localTrackId,
        localUri = localUri,
        sourceSongId = sourceSongId
    )

    companion object {
        fun fromNCMSong(
            song: NCMSong,
            playlistId: String,
            orderIndex: Int
        ): SavedPlaylistSongEntity = SavedPlaylistSongEntity(
            playlistId = playlistId,
            songId = song.id,
            name = song.name,
            artistsText = song.artistsText,
            albumName = song.albumName,
            albumId = song.albumId,
            coverUrlString = song.coverUrlString,
            durationMs = song.durationMs,
            orderIndex = orderIndex,
            localTrackId = song.localTrackId,
            localUri = song.localUri,
            sourceSongId = song.sourceSongId
        )
    }
}

@Entity(tableName = "saved_online_playlists")
data class SavedOnlinePlaylistEntity(
    @PrimaryKey val playlistId: Long,
    val name: String,
    val coverUrlString: String = "",
    val creatorName: String = "",
    val playCount: Long = 0L,
    val trackCount: Int = 0,
    val savedAtMs: Long = System.currentTimeMillis()
) {
    fun toNCMPlaylist(): NCMPlaylist = NCMPlaylist(
        id = playlistId,
        name = name,
        coverUrlString = coverUrlString,
        playCount = playCount,
        trackCount = trackCount,
        creatorName = creatorName.ifEmpty { null }
    )

    companion object {
        fun fromNCMPlaylist(playlist: NCMPlaylist): SavedOnlinePlaylistEntity =
            SavedOnlinePlaylistEntity(
                playlistId = playlist.id,
                name = playlist.name,
                coverUrlString = playlist.coverUrlString,
                creatorName = playlist.creatorName.orEmpty(),
                playCount = playlist.playCount,
                trackCount = playlist.trackCount
            )
    }
}

@Entity(tableName = "saved_albums")
data class SavedAlbumEntity(
    @PrimaryKey val albumId: Long,
    val name: String,
    val artistId: Long? = null,
    val artistName: String = "",
    val coverUrlString: String = "",
    val publishTimeMs: Long = 0L,
    val size: Int = 0,
    val savedAtMs: Long = System.currentTimeMillis()
) {
    fun toNCMAlbum(): NCMAlbum = NCMAlbum(
        id = albumId,
        name = name,
        artistId = artistId,
        artistName = artistName,
        coverUrlString = coverUrlString,
        publishTimeMs = publishTimeMs,
        size = size
    )

    companion object {
        fun fromNCMAlbum(album: NCMAlbum): SavedAlbumEntity = SavedAlbumEntity(
            albumId = album.id,
            name = album.name,
            artistId = album.artistId,
            artistName = album.artistName,
            coverUrlString = album.coverUrlString,
            publishTimeMs = album.publishTimeMs,
            size = album.size
        )
    }
}

@Dao
interface LocalTrackDao {
    @Query("SELECT * FROM local_tracks ORDER BY addedAtMs DESC")
    fun observeAll(): Flow<List<LocalTrackEntity>>

    @Query("SELECT * FROM local_tracks WHERE sourceSongId IS NULL ORDER BY title ASC")
    fun observeDeviceTracks(): Flow<List<LocalTrackEntity>>

    @Query("SELECT * FROM local_tracks WHERE sourceSongId IS NOT NULL ORDER BY addedAtMs DESC")
    fun observeDownloadedTracks(): Flow<List<LocalTrackEntity>>

    @Query("SELECT * FROM local_tracks WHERE sourceSongId = :songId LIMIT 1")
    suspend fun getBySourceSongId(songId: Long): LocalTrackEntity?

    @Query("SELECT * FROM local_tracks WHERE sourceSongId IS NOT NULL")
    suspend fun getAllDownloaded(): List<LocalTrackEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(track: LocalTrackEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertAll(tracks: List<LocalTrackEntity>)

    @Query("DELETE FROM local_tracks WHERE id = :id")
    suspend fun deleteById(id: String)

    @Query("DELETE FROM local_tracks WHERE sourceSongId = :songId")
    suspend fun deleteBySourceSongId(songId: Long)

    @Query("DELETE FROM local_tracks WHERE sourceSongId IS NULL")
    suspend fun deleteAllScannedTracks()

    @Query("DELETE FROM local_tracks WHERE sourceSongId IS NOT NULL")
    suspend fun deleteAllDownloaded()
}

@Dao
interface CustomPlaylistDao {
    @Query("SELECT * FROM custom_playlists ORDER BY isFavorites DESC, updatedAtMs DESC")
    fun observeAll(): Flow<List<CustomPlaylistEntity>>

    @Query("SELECT * FROM custom_playlists WHERE isFavorites = 1 LIMIT 1")
    fun observeFavoritesPlaylist(): Flow<CustomPlaylistEntity?>

    @Query("SELECT * FROM custom_playlists WHERE isFavorites = 1 LIMIT 1")
    suspend fun getFavoritesPlaylist(): CustomPlaylistEntity?

    @Query("SELECT * FROM custom_playlists WHERE id = :id LIMIT 1")
    suspend fun getById(id: String): CustomPlaylistEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insert(playlist: CustomPlaylistEntity)

    @Update
    suspend fun update(playlist: CustomPlaylistEntity)

    @Query("DELETE FROM custom_playlists WHERE id = :id AND isFavorites = 0")
    suspend fun deleteNonFavoritesById(id: String)

    @Query("SELECT * FROM saved_playlist_songs WHERE playlistId = :playlistId ORDER BY orderIndex ASC, addedAtMs ASC")
    fun observeSongs(playlistId: String): Flow<List<SavedPlaylistSongEntity>>

    @Query("SELECT * FROM saved_playlist_songs WHERE playlistId = :playlistId ORDER BY orderIndex ASC, addedAtMs ASC")
    suspend fun getSongs(playlistId: String): List<SavedPlaylistSongEntity>

    @Query(
        """
        SELECT s.songId FROM saved_playlist_songs s
        INNER JOIN custom_playlists p ON s.playlistId = p.id
        WHERE p.isFavorites = 1
        """
    )
    fun observeFavoriteSongIds(): Flow<List<Long>>

    @Query(
        """
        SELECT EXISTS(
            SELECT 1 FROM saved_playlist_songs s
            INNER JOIN custom_playlists p ON s.playlistId = p.id
            WHERE p.isFavorites = 1 AND s.songId = :songId
        )
        """
    )
    fun observeIsFavorite(songId: Long): Flow<Boolean>

    @Query("SELECT * FROM saved_playlist_songs WHERE playlistId = :playlistId AND songId = :songId LIMIT 1")
    suspend fun getSongInPlaylist(playlistId: String, songId: Long): SavedPlaylistSongEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertSong(song: SavedPlaylistSongEntity)

    @Query("DELETE FROM saved_playlist_songs WHERE playlistId = :playlistId AND songId = :songId")
    suspend fun deleteSong(playlistId: String, songId: Long)

    @Query("DELETE FROM saved_playlist_songs WHERE id = :id")
    suspend fun deleteSongById(id: String)

    @Query("SELECT MAX(orderIndex) FROM saved_playlist_songs WHERE playlistId = :playlistId")
    suspend fun maxOrderIndex(playlistId: String): Int?
}

@Dao
interface SavedOnlinePlaylistDao {
    @Query("SELECT * FROM saved_online_playlists ORDER BY savedAtMs DESC")
    fun observeAll(): Flow<List<SavedOnlinePlaylistEntity>>

    @Query("SELECT EXISTS(SELECT 1 FROM saved_online_playlists WHERE playlistId = :playlistId)")
    fun observeIsSaved(playlistId: Long): Flow<Boolean>

    @Query("SELECT * FROM saved_online_playlists WHERE playlistId = :playlistId LIMIT 1")
    suspend fun getById(playlistId: Long): SavedOnlinePlaylistEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(playlist: SavedOnlinePlaylistEntity)

    @Query("DELETE FROM saved_online_playlists WHERE playlistId = :playlistId")
    suspend fun deleteById(playlistId: Long)
}

@Dao
interface SavedAlbumDao {
    @Query("SELECT * FROM saved_albums ORDER BY savedAtMs DESC")
    fun observeAll(): Flow<List<SavedAlbumEntity>>

    @Query("SELECT EXISTS(SELECT 1 FROM saved_albums WHERE albumId = :albumId)")
    fun observeIsSaved(albumId: Long): Flow<Boolean>

    @Query("SELECT * FROM saved_albums WHERE albumId = :albumId LIMIT 1")
    suspend fun getById(albumId: Long): SavedAlbumEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(album: SavedAlbumEntity)

    @Query("DELETE FROM saved_albums WHERE albumId = :albumId")
    suspend fun deleteById(albumId: Long)
}

@Database(
    entities = [
        LocalTrackEntity::class,
        CustomPlaylistEntity::class,
        SavedPlaylistSongEntity::class,
        SavedOnlinePlaylistEntity::class,
        SavedAlbumEntity::class
    ],
    version = 1,
    exportSchema = false
)
abstract class GlMusicDatabase : RoomDatabase() {
    abstract fun localTrackDao(): LocalTrackDao
    abstract fun customPlaylistDao(): CustomPlaylistDao
    abstract fun savedOnlinePlaylistDao(): SavedOnlinePlaylistDao
    abstract fun savedAlbumDao(): SavedAlbumDao

    suspend fun ensureFavoritesPlaylistExists(): CustomPlaylistEntity {
        val dao = customPlaylistDao()
        val existing = dao.getFavoritesPlaylist()
        if (existing != null) return existing
        val created = CustomPlaylistEntity(
            id = FAVORITES_PLAYLIST_ID,
            name = FAVORITES_PLAYLIST_NAME,
            summary = "我喜欢的音乐",
            isFavorites = true
        )
        dao.insert(created)
        return created
    }

    companion object {
        const val FAVORITES_PLAYLIST_ID = "favorites-default-playlist"
        const val FAVORITES_PLAYLIST_NAME = "我喜欢的音乐"

        @Volatile
        private var instance: GlMusicDatabase? = null

        fun getInstance(context: Context): GlMusicDatabase =
            instance ?: synchronized(this) {
                instance ?: Room.databaseBuilder(
                    context.applicationContext,
                    GlMusicDatabase::class.java,
                    "glmusic.db"
                ).build().also { instance = it }
            }
    }
}
