package com.golove.glmusic

import com.golove.glmusic.model.CustomUnblockSourceConfig
import com.golove.glmusic.model.SoundQuality
import com.golove.glmusic.network.UnblockManager
import com.golove.glmusic.network.UnblockMatchingHelper
import com.golove.glmusic.network.UnblockResult
import com.golove.glmusic.network.UnblockSource
import com.golove.glmusic.network.UnblockUrlVerifier
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class UnblockMatchingHelperTest {

    @Test
    fun cleanText_stripsNestedBracketsAndNonAlphanumeric() {
        assertEquals("晴天", UnblockMatchingHelper.cleanText("晴天 (Live【现场版】)"))
        assertEquals("lovestory", UnblockMatchingHelper.cleanText("Love Story [Taylor's Version] 《专辑》"))
        assertEquals("helloworld", UnblockMatchingHelper.cleanText("Hello, （测试 (嵌套)） World!"))
    }

    @Test
    fun hasNegativeKeyword_detectsCoversRemixesAndClips() {
        assertTrue(UnblockMatchingHelper.hasNegativeKeyword("七里香 (DJ版)"))
        assertTrue(UnblockMatchingHelper.hasNegativeKeyword("稻香 Cover"))
        assertTrue(UnblockMatchingHelper.hasNegativeKeyword("夜曲（伴奏带）"))
        assertTrue(UnblockMatchingHelper.hasNegativeKeyword("晴天 铃声剪辑"))
        assertFalse(UnblockMatchingHelper.hasNegativeKeyword("七里香 (Live)"))
    }

    @Test
    fun isMatch_enforcesNegativeKeywordsArtistTitleAndDurationTolerance() {
        // Exact match within ±12s
        assertTrue(
            UnblockMatchingHelper.isMatch(
                candidateTitle = "晴天 (高清版)",
                candidateArtist = "周杰伦",
                candidateDurationSec = 269,
                targetTitle = "晴天",
                targetArtist = "周杰伦",
                targetDurationSec = 275
            )
        )

        // Multi-artist split match
        assertTrue(
            UnblockMatchingHelper.isMatch(
                candidateTitle = "珊瑚海",
                candidateArtist = "周杰伦",
                candidateDurationSec = 250,
                targetTitle = "珊瑚海",
                targetArtist = "周杰伦 / 梁心颐",
                targetDurationSec = 256
            )
        )

        // Rejects cover / DJ remix
        assertFalse(
            UnblockMatchingHelper.isMatch(
                candidateTitle = "晴天 (翻唱版)",
                candidateArtist = "周杰伦",
                candidateDurationSec = 270,
                targetTitle = "晴天",
                targetArtist = "周杰伦",
                targetDurationSec = 270
            )
        )

        // Rejects wrong artist
        assertFalse(
            UnblockMatchingHelper.isMatch(
                candidateTitle = "晴天",
                candidateArtist = "某素人",
                candidateDurationSec = 270,
                targetTitle = "晴天",
                targetArtist = "周杰伦",
                targetDurationSec = 270
            )
        )

        // Rejects wrong title
        assertFalse(
            UnblockMatchingHelper.isMatch(
                candidateTitle = "七里香",
                candidateArtist = "周杰伦",
                candidateDurationSec = 270,
                targetTitle = "晴天",
                targetArtist = "周杰伦",
                targetDurationSec = 270
            )
        )

        // Rejects duration diff > 12s
        assertFalse(
            UnblockMatchingHelper.isMatch(
                candidateTitle = "晴天",
                candidateArtist = "周杰伦",
                candidateDurationSec = 290,
                targetTitle = "晴天",
                targetArtist = "周杰伦",
                targetDurationSec = 270
            )
        )

        // Allows boundary diff == 12s and missing duration (<= 0)
        assertTrue(
            UnblockMatchingHelper.isMatch(
                candidateTitle = "晴天",
                candidateArtist = "周杰伦",
                candidateDurationSec = 282,
                targetTitle = "晴天",
                targetArtist = "周杰伦",
                targetDurationSec = 270
            )
        )
        assertTrue(
            UnblockMatchingHelper.isMatch(
                candidateTitle = "晴天",
                candidateArtist = "周杰伦",
                candidateDurationSec = 0,
                targetTitle = "晴天",
                targetArtist = "周杰伦",
                targetDurationSec = 270
            )
        )
    }

    @Test
    fun soundQuality_matchesMacUnblockQualities() {
        assertEquals(listOf("128", "320"), SoundQuality.STANDARD.targetUnblockQualities)
        assertEquals(listOf("320"), SoundQuality.EXHIGH.targetUnblockQualities)
        assertEquals(listOf("flac", "320"), SoundQuality.LOSSLESS.targetUnblockQualities)
        assertEquals(listOf("999", "320"), SoundQuality.HIRES.targetUnblockQualities)
    }

    @Test
    fun unblockUrlVerifier_validatesAndNormalizesUrls() {
        assertTrue(UnblockUrlVerifier.isPlayableRemoteUrl("https://api.qlm.org.cn/a.mp3"))
        assertTrue(UnblockUrlVerifier.isPlayableRemoteUrl("http://cdn.example.com/a.flac"))
        assertFalse(UnblockUrlVerifier.isPlayableRemoteUrl(""))
        assertFalse(UnblockUrlVerifier.isPlayableRemoteUrl("file:///tmp/a.mp3"))

        assertEquals(
            "https://m701.music.126.net/song.mp3",
            UnblockUrlVerifier.normalizeAudioUrl("http://m701.music.126.net/song.mp3")
        )
        assertEquals(
            "http://cdn.example.com/song.mp3",
            UnblockUrlVerifier.normalizeAudioUrl("http://cdn.example.com/song.mp3")
        )
    }

    @Test
    fun unblockManager_ordersSourcesCustomThenQlmThenGdThenKuwo() {
        val manager = UnblockManager()
        val sources = manager.buildSources(
            customSources = listOf(
                CustomUnblockSourceConfig(id = "c1", name = "自建源", baseURL = "https://example.com")
            ),
            qlmSourceEnabled = true,
            gdSourceEnabled = true,
            smartKuwoEnabled = true
        )
        assertEquals(
            listOf("自建源", "七零喵", "GD音乐台", "酷我智能匹配", "网易云外链探测"),
            sources.map { it.name }
        )
    }

    @Test
    fun unblockManager_matchVerifiedSkipsRejectedCandidates() = runBlocking {
        val manager = UnblockManager(
            urlValidator = { url, _ -> !url.contains("trial") }
        )
        val sources = listOf(
            object : UnblockSource {
                override val name = "试听源"
                override suspend fun match(id: Long, title: String?, artist: String?, durationSec: Int, quality: String) =
                    UnblockResult("https://cdn.example.com/trial.mp3", quality, name)
            },
            object : UnblockSource {
                override val name = "完整源"
                override suspend fun match(id: Long, title: String?, artist: String?, durationSec: Int, quality: String) =
                    UnblockResult("https://cdn.example.com/full.flac", quality, name)
            }
        )

        val matched = manager.matchVerified(sources, 186016L, "晴天", "周杰伦", 269, "flac")
        assertEquals("https://cdn.example.com/full.flac", matched?.url)
        assertEquals("完整源", matched?.platform)
    }
}
