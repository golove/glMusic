package com.golove.glmusic.model

import kotlin.math.abs
import kotlin.math.pow

data class LyricWord(
    val startSec: Double,
    val durationSec: Double,
    val text: String
)

data class LyricLine(
    val timeSec: Double?,
    val durationSec: Double? = null,
    val text: String,
    val translation: String? = null,
    val words: List<LyricWord>? = null
)

data class ParsedLyrics(
    val lines: List<LyricLine>,
    val isTimeSynced: Boolean,
    val hasWordTiming: Boolean
) {
    fun activeLineIndex(currentSec: Double): Int? =
        LyricParser.activeLineIndex(lines = lines, currentSec = currentSec)

    companion object {
        val EMPTY = ParsedLyrics(
            lines = emptyList(),
            isTimeSynced = false,
            hasWordTiming = false
        )
    }
}

object LyricParser {
    private val yrcLineRegex = Regex("""^\[(\d+),(\d+)\](.*)$""")
    private val yrcWordRegex = Regex("""\((\d+),(\d+),\d+\)([^(]*)""")
    private val lrcTimestampRegex = Regex("""\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]""")
    private val anyTagRegex = Regex("""\[[^\]]*\]""")
    private val bracketCleanupRegex = Regex("""[\(\[\{（【][^)\]\}）】]*[\)\]\}）】]""")
    private val nonAlnumRegex = Regex("""[^\p{L}\p{N}]""")

    fun parse(lrc: String, tlyric: String? = null, yrc: String? = null): ParsedLyrics {
        if (!yrc.isNullOrBlank()) {
            val parsedYrc = parseYRC(yrc, tlyric)
            if (parsedYrc != null) return parsedYrc
        }
        val trimmedLrc = lrc.trim()
        if (trimmedLrc.isEmpty()) return ParsedLyrics.EMPTY
        return parseLRC(trimmedLrc, tlyric)
    }

    /**
     * Parses NetEase YRC word-level lyrics (`[lineStartMs,lineDurationMs](wordStartMs,wordDurationMs,0)word...`).
     * Requires >= 3 valid timed lines; merges nearest `tlyric` entry within < 1.0s.
     */
    fun parseYRC(yrc: String, tlyric: String? = null): ParsedLyrics? {
        val rawLines = mutableListOf<LyricLine>()
        for (rawLine in yrc.lines()) {
            val lineMatch = yrcLineRegex.matchEntire(rawLine.trimEnd('\r')) ?: continue
            val startMs = lineMatch.groupValues[1].toDoubleOrNull() ?: continue
            val durationMs = lineMatch.groupValues[2].toDoubleOrNull()
            val rest = lineMatch.groupValues[3]

            val words = mutableListOf<LyricWord>()
            val textBuilder = StringBuilder()
            for (wordMatch in yrcWordRegex.findAll(rest)) {
                val wStart = wordMatch.groupValues[1].toDoubleOrNull() ?: continue
                val wDur = wordMatch.groupValues[2].toDoubleOrNull() ?: continue
                val wText = wordMatch.groupValues[3]
                if (wText.isEmpty()) continue
                words += LyricWord(
                    startSec = wStart / 1000.0,
                    durationSec = wDur / 1000.0,
                    text = wText
                )
                textBuilder.append(wText)
            }

            val lineText = textBuilder.toString().trim()
            if (lineText.isEmpty()) continue

            rawLines += LyricLine(
                timeSec = startMs / 1000.0,
                durationSec = durationMs?.div(1000.0),
                text = lineText,
                translation = null,
                words = words.ifEmpty { null }
            )
        }

        if (rawLines.size < 3) return null

        val translations = tlyric?.let { extractTimedEntries(it) }.orEmpty()
        val finalLines = if (translations.isEmpty()) {
            rawLines
        } else {
            rawLines.map { line ->
                val t = line.timeSec ?: return@map line
                val nearest = translations.minByOrNull { abs(it.first - t) }
                if (nearest != null && abs(nearest.first - t) < 1.0) {
                    line.copy(translation = nearest.second)
                } else {
                    line
                }
            }
        }

        return ParsedLyrics(
            lines = finalLines,
            isTimeSynced = true,
            hasWordTiming = finalLines.any { !it.words.isNullOrEmpty() }
        )
    }

    /**
     * Parses standard LRC (supporting multi-tag lines) with `<= 0.35s` translation merge,
     * falling back to plain-text lines when no timestamps are found.
     */
    fun parseLRC(lrc: String, tlyric: String? = null): ParsedLyrics {
        val primaryEntries = extractTimedEntries(lrc)
        if (primaryEntries.isNotEmpty()) {
            val translationEntries = tlyric?.let { extractTimedEntries(it) }.orEmpty()
            val merged = mergeTranslations(primaryEntries, translationEntries)
            return ParsedLyrics(
                lines = merged,
                isTimeSynced = true,
                hasWordTiming = false
            )
        }

        val plainLines = lrc.lines()
            .map { anyTagRegex.replace(it, "").trim() }
            .filter { it.isNotEmpty() }
            .map { text ->
                LyricLine(
                    timeSec = null,
                    durationSec = null,
                    text = text,
                    translation = null,
                    words = null
                )
            }

        return ParsedLyrics(
            lines = plainLines,
            isTimeSynced = false,
            hasWordTiming = false
        )
    }

    fun activeLineIndex(lines: List<LyricLine>, currentSec: Double): Int? {
        if (lines.isEmpty()) return null
        var low = 0
        var high = lines.lastIndex
        var result: Int? = null
        val target = currentSec + 0.12

        while (low <= high) {
            val mid = (low + high) ushr 1
            val lineTime = lines[mid].timeSec ?: return null
            if (lineTime <= target) {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result
    }

    fun pickBestMatchingSong(
        title: String,
        artist: String,
        durationMs: Long,
        candidates: List<NCMSong>
    ): NCMSong? {
        val targetTitle = normalizeMatchToken(title)
        if (targetTitle.isEmpty()) return null

        val rawArtist = artist.trim()
        val hasKnownArtist = rawArtist.isNotEmpty() &&
            rawArtist != "未知歌手" &&
            !rawArtist.equals("unknown", ignoreCase = true)
        val targetArtist = if (hasKnownArtist) normalizeMatchToken(rawArtist) else ""

        var bestSong: NCMSong? = null
        var bestScore = 0

        for (candidate in candidates) {
            if (candidate.id <= 0L) continue
            val candTitle = normalizeMatchToken(candidate.name)
            if (candTitle.isEmpty()) continue

            var score = when {
                candTitle == targetTitle -> 60
                candTitle.contains(targetTitle) || targetTitle.contains(candTitle) -> 30
                else -> continue
            }

            if (targetArtist.isNotEmpty()) {
                val candArtist = normalizeMatchToken(candidate.artistsText)
                if (candArtist == targetArtist) {
                    score += 35
                } else if (candArtist.contains(targetArtist) || targetArtist.contains(candArtist)) {
                    score += 24
                }
            }

            if (durationMs > 0L && candidate.durationMs > 0L) {
                val diffSec = abs(durationMs - candidate.durationMs) / 1000L
                when {
                    diffSec <= 5L -> score += 20
                    diffSec <= 15L -> score += 10
                    diffSec > 45L -> score -= 25
                }
            }

            if (score > bestScore) {
                bestScore = score
                bestSong = candidate
            }
        }

        return if (bestScore >= 35) bestSong else null
    }

    private fun extractTimedEntries(raw: String): List<Pair<Double, String>> {
        val results = mutableListOf<Pair<Double, String>>()
        for (rawLine in raw.lines()) {
            val matches = lrcTimestampRegex.findAll(rawLine).toList()
            if (matches.isEmpty()) continue

            val cleanText = anyTagRegex.replace(rawLine, "").trim()
            if (cleanText.isEmpty()) continue

            for (match in matches) {
                val mins = match.groupValues[1].toDoubleOrNull() ?: continue
                val secs = match.groupValues[2].toDoubleOrNull() ?: continue
                val fracStr = match.groupValues[3]
                val frac = if (fracStr.isNotEmpty()) {
                    val valNum = fracStr.toDoubleOrNull() ?: 0.0
                    valNum / 10.0.pow(fracStr.length.toDouble())
                } else {
                    0.0
                }
                results += (mins * 60.0 + secs + frac) to cleanText
            }
        }
        return results.sortedBy { it.first }
    }

    private fun mergeTranslations(
        primary: List<Pair<Double, String>>,
        translations: List<Pair<Double, String>>
    ): List<LyricLine> {
        var transCursor = 0
        return primary.map { (time, text) ->
            while (transCursor < translations.size && translations[transCursor].first < time - 0.35) {
                transCursor++
            }
            val matchedTranslation = if (transCursor < translations.size) {
                val candidate = translations[transCursor]
                if (abs(candidate.first - time) <= 0.35) candidate.second else null
            } else {
                null
            }
            LyricLine(
                timeSec = time,
                durationSec = null,
                text = text,
                translation = matchedTranslation,
                words = null
            )
        }
    }

    private fun normalizeMatchToken(raw: String): String {
        val noBrackets = bracketCleanupRegex.replace(raw.lowercase(), "")
        return nonAlnumRegex.replace(noBrackets, "")
    }
}
