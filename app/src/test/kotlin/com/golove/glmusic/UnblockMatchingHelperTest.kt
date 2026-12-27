package com.golove.glmusic

import com.golove.glmusic.network.UnblockMatchingHelper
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
}
