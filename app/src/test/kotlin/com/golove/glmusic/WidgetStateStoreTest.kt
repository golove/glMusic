package com.golove.glmusic

import com.golove.glmusic.model.NCMSong
import com.golove.glmusic.model.PlaybackMode
import com.golove.glmusic.player.PlayerUiState
import com.golove.glmusic.widget.WidgetSnapshot
import com.golove.glmusic.widget.WidgetStateStore
import com.golove.glmusic.widget.WidgetTrackPreview
import kotlinx.serialization.encodeToString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetStateStoreTest {

    private fun sampleSong(id: Long, name: String, artist: String = "Artist $id") = NCMSong(
        id = id,
        name = name,
        artistsText = artist,
        albumName = "Album $id",
        durationMs = 210_000L
    )

    @Test
    fun widgetSnapshot_jsonRoundTrip_preservesAllFields() {
        val original = WidgetSnapshot(
            songId = 1001L,
            title = "晴天",
            artist = "周杰伦",
            album = "叶惠美",
            isPlaying = true,
            sourceLabel = "极高",
            coverPath = "/data/user/0/com.golove.glmusic/files/widget_cover.jpg",
            upNext = listOf(
                WidgetTrackPreview(queueIndex = 1, title = "七里香", artist = "周杰伦"),
                WidgetTrackPreview(queueIndex = 2, title = "以父之名", artist = "周杰伦"),
                WidgetTrackPreview(queueIndex = 3, title = "东风破", artist = "周杰伦")
            ),
            updatedAtMs = 1_735_000_000_000L
        )

        val encoded = WidgetStateStore.json.encodeToString(original)
        val decoded = WidgetStateStore.json.decodeFromString<WidgetSnapshot>(encoded)

        assertEquals(original, decoded)
    }

    @Test
    fun fromPlayerState_whenIdle_returnsDefaultSnapshot() {
        val state = PlayerUiState()
        val snapshot = WidgetSnapshot.fromPlayerState(
            state = state,
            coverPath = "/ignored/path.jpg",
            updatedAtMs = 12345L
        )

        assertNull(snapshot.songId)
        assertEquals(WidgetSnapshot.DEFAULT_TITLE, snapshot.title)
        assertEquals(WidgetSnapshot.DEFAULT_ARTIST, snapshot.artist)
        assertFalse(snapshot.isPlaying)
        assertNull(snapshot.coverPath)
        assertTrue(snapshot.upNext.isEmpty())
        assertEquals(12345L, snapshot.updatedAtMs)
    }

    @Test
    fun fromPlayerState_extractsUpToThreeUpNextTracksAndWrapsInRepeatAll() {
        val queue = (0..4).map { idx ->
            sampleSong(id = idx.toLong() + 1L, name = "Track $idx", artist = "Singer $idx")
        }

        val midState = PlayerUiState(
            currentSong = queue[1],
            queue = queue,
            currentIndex = 1,
            isPlaying = true,
            playSourceLabel = "无损",
            playbackMode = PlaybackMode.REPEAT_ALL
        )
        val midSnapshot = WidgetSnapshot.fromPlayerState(
            state = midState,
            coverPath = "/tmp/cover.jpg",
            updatedAtMs = 999L
        )

        assertEquals(2L, midSnapshot.songId)
        assertEquals("Track 1", midSnapshot.title)
        assertEquals("Singer 1", midSnapshot.artist)
        assertEquals("Album 2", midSnapshot.album)
        assertEquals("无损", midSnapshot.sourceLabel)
        assertEquals("/tmp/cover.jpg", midSnapshot.coverPath)
        assertTrue(midSnapshot.isPlaying)
        assertEquals(
            listOf(
                WidgetTrackPreview(2, "Track 2", "Singer 2"),
                WidgetTrackPreview(3, "Track 3", "Singer 3"),
                WidgetTrackPreview(4, "Track 4", "Singer 4")
            ),
            midSnapshot.upNext
        )

        val tailState = midState.copy(currentSong = queue[4], currentIndex = 4)
        val tailSnapshot = WidgetSnapshot.fromPlayerState(
            state = tailState,
            coverPath = null,
            updatedAtMs = 1000L
        )
        assertEquals(
            listOf(
                WidgetTrackPreview(0, "Track 0", "Singer 0"),
                WidgetTrackPreview(1, "Track 1", "Singer 1"),
                WidgetTrackPreview(2, "Track 2", "Singer 2")
            ),
            tailSnapshot.upNext
        )
    }

    @Test
    fun fromPlayerState_repeatOneDoesNotWrapAroundAtEndOfQueue() {
        val queue = listOf(
            sampleSong(1L, "First"),
            sampleSong(2L, "Second")
        )
        val state = PlayerUiState(
            currentSong = queue[1],
            queue = queue,
            currentIndex = 1,
            isPlaying = false,
            playbackMode = PlaybackMode.REPEAT_ONE
        )

        val snapshot = WidgetSnapshot.fromPlayerState(state, coverPath = null, updatedAtMs = 42L)
        assertTrue(snapshot.upNext.isEmpty())
    }
}
