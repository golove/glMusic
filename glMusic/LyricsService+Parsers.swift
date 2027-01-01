//
//  LyricsService+Parsers.swift
//  glMusic
//

import Foundation

nonisolated extension LyricsService {

    // MARK: - Unified Parse Entry Points

    /// 兼容旧 3 参签名
    func parseLyrics(yrc: String?, lrc: String?, translation: String?) -> [LyricLine] {
        parseLyrics(
            yrc: yrc,
            klyric: nil,
            lrc: lrc,
            translation: translation,
            ytlrc: nil,
            romanization: nil,
            yromalrc: nil
        )
    }

    /// 解析歌词（优先级：YRC > KLyric > LRC/ELRC），自动关联翻译与罗马音
    func parseLyrics(
        yrc: String?,
        klyric: String?,
        lrc: String?,
        translation: String?,
        ytlrc: String? = nil,
        romanization: String? = nil,
        yromalrc: String? = nil
    ) -> [LyricLine] {
        if let yrc, !yrc.isEmpty {
            let lines = parseYRC(
                yrc: yrc,
                translation: nonEmpty(ytlrc) ?? translation,
                romanization: nonEmpty(yromalrc) ?? romanization
            )
            if !lines.isEmpty { return lines }
        }
        if let klyric, !klyric.isEmpty {
            let lines = parseKLyric(
                klyric: klyric,
                translation: nonEmpty(ytlrc) ?? translation,
                romanization: nonEmpty(yromalrc) ?? romanization
            )
            if !lines.isEmpty { return lines }
        }
        return parseLRC(lrc: lrc, translation: translation, romanization: romanization)
    }

    // MARK: - Format Detection & Serialization

    func looksLikeYRC(_ text: String) -> Bool {
        var checked = 0
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            checked += 1
            if trimmed.hasPrefix("["),
               let comma = trimmed.firstIndex(of: ","),
               let close = trimmed.firstIndex(of: "]"),
               comma < close,
               trimmed[trimmed.index(after: trimmed.startIndex)..<comma].allSatisfy(\.isNumber),
               trimmed[trimmed.index(after: comma)..<close].allSatisfy(\.isNumber),
               trimmed[trimmed.index(after: close)...].contains("(") {
                return true
            }
            if checked >= 12 { break }
        }
        return false
    }

    func looksLikeKRC(_ text: String) -> Bool {
        var checked = 0
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            checked += 1
            if trimmed.hasPrefix("["),
               let comma = trimmed.firstIndex(of: ","),
               let close = trimmed.firstIndex(of: "]"),
               comma < close,
               trimmed[trimmed.index(after: trimmed.startIndex)..<comma].allSatisfy(\.isNumber),
               trimmed[trimmed.index(after: comma)..<close].allSatisfy(\.isNumber),
               trimmed[trimmed.index(after: close)...].contains("<") {
                return true
            }
            if checked >= 12 { break }
        }
        return false
    }

    /// 将任意逐字歌词行无损序列化为标准 YRC 文本，统一离线落盘格式
    func serializeToYRC(_ lines: [LyricLine]) -> String {
        var output: [String] = []
        output.reserveCapacity(lines.count)
        for line in lines where !line.words.isEmpty {
            let lineStartMs = max(0, Int((line.time * 1000.0).rounded()))
            let lineDurMs: Int = {
                if line.duration > 0 { return Int((line.duration * 1000.0).rounded()) }
                if let last = line.words.last {
                    return max(0, Int(((last.time + last.duration - line.time) * 1000.0).rounded()))
                }
                return 0
            }()
            var row = "[\(lineStartMs),\(lineDurMs)]"
            for word in line.words {
                let wStartMs = max(0, Int((word.time * 1000.0).rounded()))
                let wDurMs = max(0, Int((word.duration * 1000.0).rounded()))
                row += "(\(wStartMs),\(wDurMs),0)\(word.text)"
            }
            output.append(row)
        }
        return output.joined(separator: "\n")
    }

    // MARK: - YRC Parser (Zero-Regex UTF-8, Trailing Offset & Literal Parentheses Safe)

    func parseYRC(yrc: String, translation: String?, romanization: String? = nil) -> [LyricLine] {
        guard !yrc.isEmpty else { return [] }

        struct RawYRCLine {
            let startTime: TimeInterval
            let duration: TimeInterval
            let text: String
            let words: [(start: TimeInterval, duration: TimeInterval, text: String)]
        }

        var rawLines: [RawYRCLine] = []
        rawLines.reserveCapacity(64)
        var fileOffsetSec: Double = 0

        yrc.withUTF8Span { bytes in
            var idx = 0
            let count = bytes.count
            while idx < count {
                let lineEnd = Self.findLineEnd(bytes, from: idx)
                let (s, e) = Self.trimASCIIWhitespace(bytes, start: idx, end: lineEnd)
                idx = lineEnd + 1

                guard s < e, bytes[s] == 0x5B /* '[' */ else { continue }

                if let offsetSec = Self.parseOffsetTag(bytes, start: s, end: e) {
                    fileOffsetSec = offsetSec
                    continue
                }

                // 解析 [startMs,durMs]body
                var p = s + 1
                guard let lineStartMs = Self.parseUnsignedInt(bytes, index: &p, end: e),
                      p < e, bytes[p] == 0x2C /* ',' */ else { continue }
                p += 1
                guard let lineDurMs = Self.parseUnsignedInt(bytes, index: &p, end: e),
                      p < e, bytes[p] == 0x5D /* ']' */ else { continue }
                p += 1

                let lineStartTime = Double(lineStartMs) / 1000.0
                let lineDuration = Double(lineDurMs) / 1000.0

                var rawWords: [(start: TimeInterval, duration: TimeInterval, text: String)] = []
                var fullText = ""
                var wp = p
                while wp < e {
                    guard let (wStartMs, wDurMs, textStart) = Self.parseYRCWordTag(bytes, at: wp, end: e) else {
                        wp += 1
                        continue
                    }

                    // 只有遇到下一个合法词标签 `(digits,digits[,digits])` 时才结束当前词，保留歌词中的字面括号
                    var cursor = textStart
                    while cursor < e {
                        if bytes[cursor] == 0x28 /* '(' */,
                           Self.parseYRCWordTag(bytes, at: cursor, end: e) != nil {
                            break
                        }
                        cursor += 1
                    }
                    wp = cursor

                    if cursor > textStart {
                        let wText = Self.decodeUTF8(bytes, start: textStart, end: cursor)
                        if !wText.isEmpty {
                            rawWords.append((Double(wStartMs) / 1000.0, Double(wDurMs) / 1000.0, wText))
                            fullText += wText
                        }
                    }
                }

                let cleanText = Self.trimWhitespace(fullText)
                guard !cleanText.isEmpty else { continue }

                rawLines.append(RawYRCLine(
                    startTime: lineStartTime,
                    duration: lineDuration,
                    text: cleanText,
                    words: rawWords
                ))
            }
        }

        guard !rawLines.isEmpty else { return [] }

        var lines: [LyricLine] = []
        lines.reserveCapacity(rawLines.count)
        for raw in rawLines {
            let adjustedWords = raw.words.map {
                LyricWord(time: max(0, $0.start + fileOffsetSec), duration: $0.duration, text: $0.text)
            }
            var startWord = 0
            var endWord = adjustedWords.count
            while startWord < endWord && Self.isBlank(adjustedWords[startWord].text) { startWord += 1 }
            while endWord > startWord && Self.isBlank(adjustedWords[endWord - 1].text) { endWord -= 1 }
            let finalWords = (startWord == 0 && endWord == adjustedWords.count)
                ? adjustedWords
                : (startWord < endWord ? Array(adjustedWords[startWord..<endWord]) : adjustedWords)

            lines.append(LyricLine(
                time: max(0, raw.startTime + fileOffsetSec),
                text: raw.text,
                duration: raw.duration,
                words: finalWords
            ))
        }

        attachTranslation(to: &lines, translation: translation)
        attachRomanization(to: &lines, romanization: romanization)
        lines.sort { $0.time < $1.time }
        return lines
    }

    // MARK: - LRC & Enhanced LRC Parser (Multi-Timestamp & `<mm:ss.xx>` Word Sync)

    func parseLRC(lrc: String?, translation: String?, romanization: String? = nil) -> [LyricLine] {
        guard let lrc, !lrc.isEmpty else { return [] }

        var rawEntries: [(rawTime: TimeInterval, text: String)] = []
        rawEntries.reserveCapacity(64)
        var fileOffsetSec: Double = 0

        lrc.withUTF8Span { bytes in
            var idx = 0
            let count = bytes.count
            while idx < count {
                let lineEnd = Self.findLineEnd(bytes, from: idx)
                let (s, e) = Self.trimASCIIWhitespace(bytes, start: idx, end: lineEnd)
                idx = lineEnd + 1

                guard s < e, bytes[s] == 0x5B /* '[' */ else { continue }

                if let offsetSec = Self.parseOffsetTag(bytes, start: s, end: e) {
                    fileOffsetSec = offsetSec
                    continue
                }

                // 循环解析行首所有连续时间戳 `[00:12.00][01:20.00]副歌`
                var timestamps: [TimeInterval] = []
                var cursor = s
                while cursor < e && bytes[cursor] == 0x5B {
                    if let (timeSec, nextPos) = Self.parseLRCTimestamp(bytes, start: cursor, end: e) {
                        timestamps.append(timeSec)
                        cursor = nextPos
                    } else {
                        break
                    }
                }
                guard !timestamps.isEmpty else { continue }

                let (ts, te) = Self.trimASCIIWhitespace(bytes, start: cursor, end: e)
                guard ts < te else { continue }
                let text = Self.decodeUTF8(bytes, start: ts, end: te)
                guard !text.isEmpty else { continue }

                for timeSec in timestamps {
                    rawEntries.append((timeSec, text))
                }
            }
        }

        guard !rawEntries.isEmpty else { return [] }
        rawEntries.sort { $0.rawTime < $1.rawTime }

        var lines: [LyricLine] = []
        lines.reserveCapacity(rawEntries.count)
        for i in 0..<rawEntries.count {
            let entry = rawEntries[i]
            let adjustedTime = max(0, entry.rawTime + fileOffsetSec)
            let nextLineTime: TimeInterval? = (i + 1 < rawEntries.count)
                ? max(0, rawEntries[i + 1].rawTime + fileOffsetSec)
                : nil

            if let elrc = parseEnhancedLRCLine(
                entry.text,
                lineStartTime: adjustedTime,
                fileOffsetSec: fileOffsetSec,
                nextLineTime: nextLineTime
            ) {
                lines.append(LyricLine(
                    time: adjustedTime,
                    text: elrc.cleanText,
                    duration: elrc.duration,
                    words: elrc.words
                ))
            } else {
                lines.append(LyricLine(time: adjustedTime, text: entry.text))
            }
        }

        attachTranslation(to: &lines, translation: translation)
        attachRomanization(to: &lines, romanization: romanization)

        // 估算普通行级歌词演唱时长（保留逐字行已算出的精准时长）
        for index in 0..<lines.count where lines[index].duration <= 0 {
            if index < lines.count - 1 {
                let diff = lines[index + 1].time - lines[index].time
                let textLength = Double(lines[index].text.count)
                let estimatedSingTime = max(1.2, min(diff - 0.4, textLength * 0.32))
                lines[index].duration = max(1.0, estimatedSingTime)
            } else {
                lines[index].duration = 5.0
            }
        }

        return lines
    }

    private func parseEnhancedLRCLine(
        _ rawText: String,
        lineStartTime: TimeInterval,
        fileOffsetSec: Double,
        nextLineTime: TimeInterval?
    ) -> (cleanText: String, duration: TimeInterval, words: [LyricWord])? {
        guard rawText.contains("<"), rawText.contains(">") else { return nil }

        var rawSegments: [(start: TimeInterval, text: String)] = []
        rawText.withUTF8Span { bytes in
            let count = bytes.count
            var i = 0
            while i < count {
                guard let (tSec, textStart) = Self.parseAngleTimestamp(bytes, start: i, end: count) else {
                    i += 1
                    continue
                }
                var j = textStart
                while j < count {
                    if bytes[j] == 0x3C /* '<' */, Self.parseAngleTimestamp(bytes, start: j, end: count) != nil {
                        break
                    }
                    j += 1
                }
                let segText = Self.decodeUTF8(bytes, start: textStart, end: j)
                rawSegments.append((max(0, tSec + fileOffsetSec), segText))
                i = j
            }
        }

        guard !rawSegments.isEmpty else { return nil }

        var words: [LyricWord] = []
        var cleanText = ""
        for idx in 0..<rawSegments.count {
            let seg = rawSegments[idx]
            guard !seg.text.isEmpty else { continue }
            let dur: TimeInterval
            if idx + 1 < rawSegments.count {
                dur = max(0.05, rawSegments[idx + 1].start - seg.start)
            } else if let nextLineTime, nextLineTime > seg.start {
                dur = min(3.0, max(0.2, nextLineTime - seg.start - 0.1))
            } else {
                dur = 0.5
            }
            words.append(LyricWord(time: seg.start, duration: dur, text: seg.text))
            cleanText += seg.text
        }

        let trimmedClean = Self.trimWhitespace(cleanText)
        guard !trimmedClean.isEmpty, !words.isEmpty else { return nil }
        let lineEnd = (words.last?.time ?? lineStartTime) + (words.last?.duration ?? 0.5)
        let lineDur = max(0.2, lineEnd - lineStartTime)
        return (trimmedClean, lineDur, words)
    }

    // MARK: - Netease KLyric Parser

    func parseKLyric(klyric: String, translation: String?, romanization: String? = nil) -> [LyricLine] {
        guard !klyric.isEmpty else { return [] }

        struct RawKLine {
            let startTime: TimeInterval
            let duration: TimeInterval
            let words: [(rawStartMs: Int, durMs: Int, text: String)]
            let text: String
        }

        var rawLines: [RawKLine] = []
        var fileOffsetSec: Double = 0

        klyric.withUTF8Span { bytes in
            var idx = 0
            let count = bytes.count
            while idx < count {
                let lineEnd = Self.findLineEnd(bytes, from: idx)
                let (s, e) = Self.trimASCIIWhitespace(bytes, start: idx, end: lineEnd)
                idx = lineEnd + 1

                guard s < e, bytes[s] == 0x5B /* '[' */ else { continue }
                if let offsetSec = Self.parseOffsetTag(bytes, start: s, end: e) {
                    fileOffsetSec = offsetSec
                    continue
                }

                let lineStartTime: TimeInterval
                let lineDur: TimeInterval
                var bodyStart = s

                if let (lrcTime, afterTs) = Self.parseLRCTimestamp(bytes, start: s, end: e) {
                    lineStartTime = lrcTime
                    lineDur = 0
                    bodyStart = afterTs
                } else {
                    var p = s + 1
                    guard let startMs = Self.parseUnsignedInt(bytes, index: &p, end: e),
                          p < e, bytes[p] == 0x2C /* ',' */,
                          { p += 1; return true }(),
                          let durMs = Self.parseUnsignedInt(bytes, index: &p, end: e),
                          p < e, bytes[p] == 0x5D /* ']' */ else { continue }
                    lineStartTime = Double(startMs) / 1000.0
                    lineDur = Double(durMs) / 1000.0
                    bodyStart = p + 1
                }

                var rawWords: [(rawStartMs: Int, durMs: Int, text: String)] = []
                var fullText = ""
                var wp = bodyStart
                while wp < e {
                    guard let (wStartMs, wDurMs, textStart) = Self.parseYRCWordTag(bytes, at: wp, end: e) else {
                        wp += 1
                        continue
                    }
                    var cursor = textStart
                    while cursor < e {
                        if bytes[cursor] == 0x28, Self.parseYRCWordTag(bytes, at: cursor, end: e) != nil {
                            break
                        }
                        cursor += 1
                    }
                    wp = cursor
                    if cursor > textStart {
                        let wText = Self.decodeUTF8(bytes, start: textStart, end: cursor)
                        if !wText.isEmpty {
                            rawWords.append((wStartMs, wDurMs, wText))
                            fullText += wText
                        }
                    }
                }

                let cleanText = Self.trimWhitespace(fullText)
                guard !cleanText.isEmpty, !rawWords.isEmpty else { continue }
                rawLines.append(RawKLine(startTime: lineStartTime, duration: lineDur, words: rawWords, text: cleanText))
            }
        }

        guard !rawLines.isEmpty else { return [] }

        var lines: [LyricLine] = []
        lines.reserveCapacity(rawLines.count)
        for raw in rawLines {
            let lineStartMs = raw.startTime * 1000.0
            let firstWordStart = Double(raw.words[0].rawStartMs)
            // 若首个词时间明显小于行首时间（例如行在 12000ms，词从 0 或 200ms 起），按相对偏移处理
            let isRelative = firstWordStart < 1_000 && lineStartMs > 2_000

            let words = raw.words.map { w -> LyricWord in
                let absStartMs = isRelative ? (lineStartMs + Double(w.rawStartMs)) : Double(w.rawStartMs)
                return LyricWord(
                    time: max(0, absStartMs / 1000.0 + fileOffsetSec),
                    duration: Double(max(0, w.durMs)) / 1000.0,
                    text: w.text
                )
            }

            let adjustedStart = max(0, raw.startTime + fileOffsetSec)
            let computedDur: TimeInterval = {
                if raw.duration > 0 { return raw.duration }
                if let last = words.last { return max(0.2, last.time + last.duration - adjustedStart) }
                return 0
            }()

            lines.append(LyricLine(
                time: adjustedStart,
                text: raw.text,
                duration: computedDur,
                words: words
            ))
        }

        attachTranslation(to: &lines, translation: translation)
        attachRomanization(to: &lines, romanization: romanization)
        lines.sort { $0.time < $1.time }
        return lines
    }

    static func formatLRCTimestamp(_ seconds: TimeInterval) -> String {
        let totalMs = max(0, Int((seconds * 1000.0).rounded()))
        let m = totalMs / 60_000
        let s = (totalMs % 60_000) / 1000
        let ms = totalMs % 1000
        return String(format: "[%02d:%02d.%03d]", m, s, ms)
    }

    // MARK: - Translation & Romanization Attachment

    func attachTranslation(to lines: inout [LyricLine], translation: String?) {
        attachTimedMetadata(to: &lines, raw: translation) { line, text in
            line.translation = text
        }
    }

    func attachRomanization(to lines: inout [LyricLine], romanization: String?) {
        attachTimedMetadata(to: &lines, raw: romanization) { line, text in
            line.romanization = text
        }
    }

    func attachTimedMetadata(
        to lines: inout [LyricLine],
        raw: String?,
        assign: (inout LyricLine, String) -> Void
    ) {
        guard let raw, !raw.isEmpty, !lines.isEmpty else { return }

        var dict: [Int: String] = [:]
        dict.reserveCapacity(lines.count)

        raw.withUTF8Span { bytes in
            var idx = 0
            let count = bytes.count
            while idx < count {
                let lineEnd = Self.findLineEnd(bytes, from: idx)
                let (s, e) = Self.trimASCIIWhitespace(bytes, start: idx, end: lineEnd)
                idx = lineEnd + 1

                guard s < e, bytes[s] == 0x5B /* '[' */ else { continue }
                var timestamps: [TimeInterval] = []
                var cursor = s
                while cursor < e && bytes[cursor] == 0x5B {
                    if let (timeSec, nextPos) = Self.parseLRCTimestamp(bytes, start: cursor, end: e) {
                        timestamps.append(timeSec)
                        cursor = nextPos
                    } else {
                        break
                    }
                }
                guard !timestamps.isEmpty else { continue }

                let (ts, te) = Self.trimASCIIWhitespace(bytes, start: cursor, end: e)
                if ts < te {
                    let text = Self.decodeUTF8(bytes, start: ts, end: te)
                    if !text.isEmpty {
                        for t in timestamps {
                            dict[Int((t * 10).rounded())] = text
                        }
                    }
                }
            }
        }

        guard !dict.isEmpty else { return }
        for lineIndex in 0..<lines.count {
            let key = Int((lines[lineIndex].time * 10).rounded())
            for offset in Self.translationProbeOffsets {
                if let matched = dict[key + offset] {
                    assign(&lines[lineIndex], matched)
                    break
                }
            }
        }
    }

    // MARK: - Low-Level Byte Scanning Helpers

    @inline(__always)
    static func findLineEnd(_ bytes: UnsafeBufferPointer<UInt8>, from start: Int) -> Int {
        var i = start
        let count = bytes.count
        while i < count {
            let b = bytes[i]
            if b == 0x0A || b == 0x0D { return i }
            i += 1
        }
        return count
    }

    @inline(__always)
    static func trimASCIIWhitespace(_ bytes: UnsafeBufferPointer<UInt8>, start: Int, end: Int) -> (Int, Int) {
        var s = start
        var e = end
        while s < e && (bytes[s] == 0x20 || bytes[s] == 0x09) { s += 1 }
        while e > s && (bytes[e - 1] == 0x20 || bytes[e - 1] == 0x09) { e -= 1 }
        return (s, e)
    }

    @inline(__always)
    static func parseUnsignedInt(_ bytes: UnsafeBufferPointer<UInt8>, index: inout Int, end: Int) -> Int? {
        let start = index
        var value = 0
        while index < end {
            let b = bytes[index]
            guard b >= 0x30 && b <= 0x39 else { break }
            value = value * 10 + Int(b - 0x30)
            index += 1
        }
        return index > start ? value : nil
    }

    static let offsetPrefixBytes: [UInt8] = [0x6F, 0x66, 0x66, 0x73, 0x65, 0x74, 0x3A] // "offset:"
    static let languagePrefixBytes: [UInt8] = [0x6C, 0x61, 0x6E, 0x67, 0x75, 0x61, 0x67, 0x65, 0x3A] // "language:"
    static let translationProbeOffsets: [Int] = [0, -1, 1, -2, 2, -3, 3]

    /// 解析 YRC / KLyric 词时间戳 `(startMs,durMs[,0])`
    @inline(__always)
    static func parseYRCWordTag(
        _ bytes: UnsafeBufferPointer<UInt8>,
        at pos: Int,
        end: Int
    ) -> (startMs: Int, durMs: Int, textStart: Int)? {
        guard pos < end, bytes[pos] == 0x28 /* '(' */ else { return nil }
        var cursor = pos + 1
        guard let startMs = parseUnsignedInt(bytes, index: &cursor, end: end),
              cursor < end, bytes[cursor] == 0x2C /* ',' */ else { return nil }
        cursor += 1
        guard let durMs = parseUnsignedInt(bytes, index: &cursor, end: end) else { return nil }
        if cursor < end, bytes[cursor] == 0x2C /* ',' */ {
            cursor += 1
            _ = parseUnsignedInt(bytes, index: &cursor, end: end)
        }
        guard cursor < end, bytes[cursor] == 0x29 /* ')' */ else { return nil }
        return (startMs, durMs, cursor + 1)
    }

    /// 解析 KRC 词时间戳 `<offsetMs,durMs[,0]>`
    @inline(__always)
    static func parseKRCWordTag(
        _ bytes: UnsafeBufferPointer<UInt8>,
        at pos: Int,
        end: Int
    ) -> (offsetMs: Int, durMs: Int, textStart: Int)? {
        guard pos < end, bytes[pos] == 0x3C /* '<' */ else { return nil }
        var cursor = pos + 1
        guard let offsetMs = parseUnsignedInt(bytes, index: &cursor, end: end),
              cursor < end, bytes[cursor] == 0x2C /* ',' */ else { return nil }
        cursor += 1
        guard let durMs = parseUnsignedInt(bytes, index: &cursor, end: end) else { return nil }
        if cursor < end, bytes[cursor] == 0x2C /* ',' */ {
            cursor += 1
            _ = parseUnsignedInt(bytes, index: &cursor, end: end)
        }
        guard cursor < end, bytes[cursor] == 0x3E /* '>' */ else { return nil }
        return (offsetMs, durMs, cursor + 1)
    }

    /// 解析 `[language:<base64>]`
    static func parseLanguageTag(_ bytes: UnsafeBufferPointer<UInt8>, start: Int, end: Int) -> String? {
        guard end - start >= 12, bytes[start] == 0x5B else { return nil }
        for k in 0..<9 {
            var b = bytes[start + 1 + k]
            if b >= 0x41 && b <= 0x5A { b += 32 }
            if b != languagePrefixBytes[k] { return nil }
        }
        guard bytes[end - 1] == 0x5D else { return nil }
        let b64Start = start + 10
        let b64End = end - 1
        guard b64End > b64Start else { return nil }
        return decodeUTF8(bytes, start: b64Start, end: b64End)
    }

    /// 解析 `[offset:±123]`（大小写不敏感）
    static func parseOffsetTag(_ bytes: UnsafeBufferPointer<UInt8>, start: Int, end: Int) -> Double? {
        guard end - start >= 10, bytes[start] == 0x5B else { return nil }
        for k in 0..<7 {
            var b = bytes[start + 1 + k]
            if b >= 0x41 && b <= 0x5A { b += 32 }
            if b != offsetPrefixBytes[k] { return nil }
        }
        var p = start + 8
        while p < end && (bytes[p] == 0x20 || bytes[p] == 0x09) { p += 1 }
        var sign = 1.0
        if p < end && bytes[p] == 0x2D /* '-' */ {
            sign = -1.0
            p += 1
        } else if p < end && bytes[p] == 0x2B /* '+' */ {
            p += 1
        }
        guard let ms = parseUnsignedInt(bytes, index: &p, end: end) else { return nil }
        while p < end && (bytes[p] == 0x20 || bytes[p] == 0x09) { p += 1 }
        guard p < end && bytes[p] == 0x5D /* ']' */ else { return nil }
        return sign * Double(ms) / 1000.0
    }

    /// 解析 `[mm:ss]` 或 `[mm:ss.xx]` / `[mm:ss.xxx]`
    @inline(__always)
    static func parseLRCTimestamp(
        _ bytes: UnsafeBufferPointer<UInt8>,
        start: Int,
        end: Int
    ) -> (TimeInterval, Int)? {
        parseDelimitedTimestamp(bytes, start: start, end: end, open: 0x5B, close: 0x5D)
    }

    /// 解析 `<mm:ss>` 或 `<mm:ss.xx>` / `<mm:ss.xxx>`（Enhanced LRC）
    @inline(__always)
    static func parseAngleTimestamp(
        _ bytes: UnsafeBufferPointer<UInt8>,
        start: Int,
        end: Int
    ) -> (TimeInterval, Int)? {
        parseDelimitedTimestamp(bytes, start: start, end: end, open: 0x3C, close: 0x3E)
    }

    @inline(__always)
    static func parseDelimitedTimestamp(
        _ bytes: UnsafeBufferPointer<UInt8>,
        start: Int,
        end: Int,
        open: UInt8,
        close: UInt8
    ) -> (TimeInterval, Int)? {
        guard end - start >= 7,
              bytes[start] == open,
              bytes[start + 3] == 0x3A /* ':' */ else { return nil }

        let d0 = bytes[start + 1], d1 = bytes[start + 2]
        let d2 = bytes[start + 4], d3 = bytes[start + 5]
        guard d0 >= 0x30, d0 <= 0x39, d1 >= 0x30, d1 <= 0x39,
              d2 >= 0x30, d2 <= 0x39, d3 >= 0x30, d3 <= 0x39 else { return nil }

        let minVal = Double((d0 - 0x30) * 10 + (d1 - 0x30))
        let secVal = Double((d2 - 0x30) * 10 + (d3 - 0x30))
        var p = start + 6
        var frac = 0.0

        if p < end && bytes[p] == 0x2E /* '.' */ {
            p += 1
            let fracStart = p
            guard let fracInt = parseUnsignedInt(bytes, index: &p, end: end) else { return nil }
            let digits = p - fracStart
            guard digits == 1 || digits == 2 || digits == 3 else { return nil }
            let divisor: Double = digits == 3 ? 1000.0 : (digits == 2 ? 100.0 : 10.0)
            frac = Double(fracInt) / divisor
        }

        guard p < end && bytes[p] == close else { return nil }
        return (minVal * 60.0 + secVal + frac, p + 1)
    }

}

extension String {
    nonisolated func withUTF8Span(_ body: (UnsafeBufferPointer<UInt8>) -> Void) {
        if let result: Void = utf8.withContiguousStorageIfAvailable({ body($0) }) {
            return result
        }
        var copy = self
        copy.withUTF8 { body($0) }
    }
}
