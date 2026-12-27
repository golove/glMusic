package com.golove.glmusic

import com.golove.glmusic.model.LyricParser
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LyricParserTest {

    @Test
    fun parseYRC_parsesWordsAndMergesTranslationWithinOneSecond() {
        val yrc = """
            {"t":0,"c":[{"tx":"作词: 方文山"}]}
            [1000,3000](1000,500,0)故(1500,500,0)事(2000,1000,0)的小黄花
            [5000,2500](5000,800,0)从(5800,700,0)出(6500,1000,0)生那年就飘着
            [9000,2000](9000,1000,0)童(10000,1000,0)年的荡秋千
        """.trimIndent()

        val tlyric = """
            [00:01.40]The little yellow flower of the story
            [00:05.10]Floating since the year of birth
            [00:12.00]Too far away
        """.trimIndent()

        val parsed = LyricParser.parse(lrc = "[00:01.00]fallback", tlyric = tlyric, yrc = yrc)
        assertTrue(parsed.isTimeSynced)
        assertTrue(parsed.hasWordTiming)
        assertEquals(3, parsed.lines.size)

        val line0 = parsed.lines[0]
        assertEquals(1.0, line0.timeSec ?: 0.0, 0.001)
        assertEquals(3.0, line0.durationSec ?: 0.0, 0.001)
        assertEquals("故事的小黄花", line0.text)
        assertEquals("The little yellow flower of the story", line0.translation)
        assertEquals(3, line0.words?.size)
        assertEquals("故", line0.words?.get(0)?.text)
        assertEquals(1.0, line0.words?.get(0)?.startSec ?: 0.0, 0.001)
        assertEquals(0.5, line0.words?.get(0)?.durationSec ?: 0.0, 0.001)

        // Line 2 is at 9.0s while nearest translation is 12.0s (diff 3.0s >= 1.0s) -> null
        assertNull(parsed.lines[2].translation)
    }

    @Test
    fun parseYRC_withFewerThanThreeLines_fallsBackToLRC() {
        val shortYrc = """
            [1000,2000](1000,1000,0)Only
            [3000,2000](3000,1000,0)Two
        """.trimIndent()
        val lrc = "[00:01.00]Fallback line"

        val parsed = LyricParser.parse(lrc = lrc, tlyric = null, yrc = shortYrc)
        assertTrue(parsed.isTimeSynced)
        assertFalse(parsed.hasWordTiming)
        assertEquals(1, parsed.lines.size)
        assertEquals("Fallback line", parsed.lines[0].text)
    }

    @Test
    fun parseLRC_supportsMultiTagLinesAndTranslationMergeWithin035s() {
        val lrc = """
            [ti:Test Song]
            [00:10.00][01:20.50]Chorus line
            [00:25.250]Second verse
        """.trimIndent()

        val tlyric = """
            [00:10.20]副歌第一遍
            [00:25.80]Too late to match
            [01:20.30]副歌第二遍
        """.trimIndent()

        val parsed = LyricParser.parseLRC(lrc, tlyric)
        assertTrue(parsed.isTimeSynced)
        assertFalse(parsed.hasWordTiming)
        assertEquals(3, parsed.lines.size)

        assertEquals(10.0, parsed.lines[0].timeSec ?: 0.0, 0.001)
        assertEquals("Chorus line", parsed.lines[0].text)
        assertEquals("副歌第一遍", parsed.lines[0].translation)

        assertEquals(25.25, parsed.lines[1].timeSec ?: 0.0, 0.001)
        assertNull(parsed.lines[1].translation)

        assertEquals(80.5, parsed.lines[2].timeSec ?: 0.0, 0.001)
        assertEquals("Chorus line", parsed.lines[2].text)
        assertEquals("副歌第二遍", parsed.lines[2].translation)
    }

    @Test
    fun parseLRC_plainTextFallback_setsUnsynced() {
        val plain = """
            First plain line

            Second plain line
        """.trimIndent()

        val parsed = LyricParser.parse(lrc = plain)
        assertFalse(parsed.isTimeSynced)
        assertFalse(parsed.hasWordTiming)
        assertEquals(2, parsed.lines.size)
        assertNull(parsed.lines[0].timeSec)
        assertEquals("First plain line", parsed.lines[0].text)
        assertNull(parsed.activeLineIndex(5.0))
    }

    @Test
    fun activeLineIndex_binarySearchHandlesLeadTimeAndBounds() {
        val lrc = """
            [00:05.00]Line 0
            [00:10.00]Line 1
            [00:20.00]Line 2
        """.trimIndent()

        val parsed = LyricParser.parseLRC(lrc)
        assertNull(parsed.activeLineIndex(4.0))
        // Within +0.12s lookahead window (4.90 + 0.12 = 5.02 >= 5.0)
        assertEquals(0, parsed.activeLineIndex(4.90))
        assertEquals(0, parsed.activeLineIndex(9.50))
        assertEquals(1, parsed.activeLineIndex(10.0))
        assertEquals(2, parsed.activeLineIndex(25.0))
        assertNotNull(parsed.activeLineIndex(25.0))
    }
}
