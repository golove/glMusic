//
//  LyricsService+KRC.swift
//  glMusic
//

import Foundation
import zlib

nonisolated extension LyricsService {

    static let krcKey: [UInt8] = [
        0x40, 0x47, 0x61, 0x77, 0x5E, 0x32, 0x74, 0x47,
        0x51, 0x36, 0x31, 0x2D, 0xCE, 0xD2, 0x6E, 0x69
    ]

    // MARK: - Kugou KRC Decryptor & Parser

    /// 解密酷狗 KRC 二进制数据（`krc1` 4 字节头 + 16 字节 XOR + zlib 解压）
    func decryptKRC(_ data: Data) -> String? {
        guard data.count > 4 else { return nil }
        let bytes = [UInt8](data)
        guard bytes[0] == 0x6B, bytes[1] == 0x72, bytes[2] == 0x63, bytes[3] == 0x31 /* "krc1" */ else {
            return nil
        }

        let payloadCount = bytes.count - 4
        var xored = Data(count: payloadCount)
        xored.withUnsafeMutableBytes { dst in
            let out = dst.bindMemory(to: UInt8.self)
            for i in 0..<payloadCount {
                out[i] = bytes[i + 4] ^ Self.krcKey[i % Self.krcKey.count]
            }
        }

        guard let inflated = Self.inflateZlib(xored),
              var decoded = String(data: inflated, encoding: .utf8) else {
            return nil
        }
        if decoded.hasPrefix("\u{FEFF}") {
            decoded.removeFirst()
        }
        return decoded
    }

    func parseKRC(krc: String, translation: String? = nil, romanization: String? = nil) -> [LyricLine] {
        parseKRCWithMetadata(krc: krc, translation: translation, romanization: romanization).lines
    }

    func parseKRCWithMetadata(
        krc: String,
        translation: String?,
        romanization: String?
    ) -> (lines: [LyricLine], embeddedTranslation: String?, embeddedRomanization: String?) {
        guard !krc.isEmpty else { return ([], nil, nil) }

        struct RawKRCLine {
            let startMs: Int
            let durMs: Int
            let words: [(offsetMs: Int, durMs: Int, text: String)]
            let text: String
        }

        var rawLines: [RawKRCLine] = []
        rawLines.reserveCapacity(64)
        var fileOffsetSec: Double = 0
        var languageBase64: String?

        krc.withUTF8Span { bytes in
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

                // 提取内嵌 [language:<base64>]
                if let langB64 = Self.parseLanguageTag(bytes, start: s, end: e) {
                    languageBase64 = langB64
                    continue
                }

                // 解析 [lineStartMs,lineDurMs]<wordOffsetMs,wordDurMs,0>字...
                var p = s + 1
                guard let lineStartMs = Self.parseUnsignedInt(bytes, index: &p, end: e),
                      p < e, bytes[p] == 0x2C /* ',' */ else { continue }
                p += 1
                guard let lineDurMs = Self.parseUnsignedInt(bytes, index: &p, end: e),
                      p < e, bytes[p] == 0x5D /* ']' */ else { continue }
                p += 1

                var rawWords: [(offsetMs: Int, durMs: Int, text: String)] = []
                var fullText = ""
                var wp = p
                while wp < e {
                    guard let (wOffsetMs, wDurMs, textStart) = Self.parseKRCWordTag(bytes, at: wp, end: e) else {
                        wp += 1
                        continue
                    }
                    var cursor = textStart
                    while cursor < e {
                        if bytes[cursor] == 0x3C /* '<' */,
                           Self.parseKRCWordTag(bytes, at: cursor, end: e) != nil {
                            break
                        }
                        cursor += 1
                    }
                    wp = cursor
                    if cursor > textStart {
                        let wText = Self.decodeUTF8(bytes, start: textStart, end: cursor)
                        if !wText.isEmpty {
                            rawWords.append((wOffsetMs, wDurMs, wText))
                            fullText += wText
                        }
                    }
                }

                let cleanText = Self.trimWhitespace(fullText)
                guard !cleanText.isEmpty else { continue }
                rawLines.append(RawKRCLine(startMs: lineStartMs, durMs: lineDurMs, words: rawWords, text: cleanText))
            }
        }

        guard !rawLines.isEmpty else { return ([], nil, nil) }

        var lines: [LyricLine] = []
        lines.reserveCapacity(rawLines.count)
        for raw in rawLines {
            let lineStartTime = max(0, Double(raw.startMs) / 1000.0 + fileOffsetSec)
            let lineDur = Double(max(0, raw.durMs)) / 1000.0
            let words = raw.words.map { w -> LyricWord in
                let wStart = max(0, Double(raw.startMs + w.offsetMs) / 1000.0 + fileOffsetSec)
                return LyricWord(time: wStart, duration: Double(max(0, w.durMs)) / 1000.0, text: w.text)
            }
            lines.append(LyricLine(
                time: lineStartTime,
                text: raw.text,
                duration: lineDur,
                words: words
            ))
        }

        let embedded = languageBase64.flatMap { Self.decodeKRCLanguage(base64: $0, lines: lines) }
        if let translation, !translation.isEmpty {
            attachTranslation(to: &lines, translation: translation)
        } else if let embTrans = embedded?.translationLines {
            for (i, text) in embTrans.enumerated() where i < lines.count && !text.isEmpty {
                lines[i].translation = text
            }
        }

        if let romanization, !romanization.isEmpty {
            attachRomanization(to: &lines, romanization: romanization)
        } else if let embRoma = embedded?.romanizationLines {
            for (i, text) in embRoma.enumerated() where i < lines.count && !text.isEmpty {
                lines[i].romanization = text
            }
        }

        lines.sort { $0.time < $1.time }
        return (lines, embedded?.translationLRC, embedded?.romanizationLRC)
    }

    private struct KRCEmbeddedLanguage {
        let translationLines: [String]?
        let romanizationLines: [String]?
        let translationLRC: String?
        let romanizationLRC: String?
    }

    private struct KRCLanguagePayload: Decodable {
        struct Entry: Decodable {
            let type: Int
            let lyricContent: [[String]]?
        }
        let content: [Entry]?
    }

    private static func decodeKRCLanguage(base64: String, lines: [LyricLine]) -> KRCEmbeddedLanguage? {
        guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              let payload = try? JSONDecoder().decode(KRCLanguagePayload.self, from: data),
              let entries = payload.content else {
            return nil
        }
        var transLines: [String]?
        var romaLines: [String]?
        for entry in entries {
            guard let rows = entry.lyricContent else { continue }
            let joined = rows.map { $0.joined().trimmingCharacters(in: .whitespaces) }
            if entry.type == 1, transLines == nil {
                transLines = joined
            } else if entry.type == 0, romaLines == nil {
                romaLines = joined
            }
        }

        func toLRC(_ items: [String]?) -> String? {
            guard let items, !items.isEmpty else { return nil }
            var rows: [String] = []
            for (idx, text) in items.enumerated() where idx < lines.count && !text.isEmpty {
                rows.append("\(formatLRCTimestamp(lines[idx].time))\(text)")
            }
            return rows.isEmpty ? nil : rows.joined(separator: "\n")
        }

        return KRCEmbeddedLanguage(
            translationLines: transLines,
            romanizationLines: romaLines,
            translationLRC: toLRC(transLines),
            romanizationLRC: toLRC(romaLines)
        )
    }

    // MARK: - Zlib Safe Inflate

    static func inflateZlib(_ data: Data, maxOutputBytes: Int = 2 * 1024 * 1024) -> Data? {
        guard !data.isEmpty else { return nil }
        var stream = z_stream()
        let initStatus = inflateInit_(&stream, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard initStatus == Z_OK else { return nil }
        defer { inflateEnd(&stream) }

        let chunkSize = 16_384
        var output = Data()
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        let success = data.withUnsafeBytes { rawInput -> Bool in
            guard let basePtr = rawInput.bindMemory(to: Bytef.self).baseAddress else { return false }
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: basePtr)
            stream.avail_in = uInt(data.count)

            while true {
                let status: Int32 = buffer.withUnsafeMutableBytes { rawOut in
                    stream.next_out = rawOut.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    return inflate(&stream, Z_NO_FLUSH)
                }
                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    if output.count + produced > maxOutputBytes { return false }
                    output.append(contentsOf: buffer[0..<produced])
                }
                if status == Z_STREAM_END {
                    return true
                }
                if status != Z_OK {
                    return false
                }
                if produced == 0 && stream.avail_in == 0 {
                    return false
                }
            }
        }

        return success ? output : nil
    }

}
