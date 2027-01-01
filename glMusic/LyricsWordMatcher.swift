//
//  LyricsWordMatcher.swift
//  glMusic
//
//  Created by glMusic on 1/1/27.
//

import Foundation

// MARK: - Pure Candidate & Lyric Overlap Scorer

nonisolated enum LyricsMatchScorer: Sendable {
    static let minimumAcceptScore: Double = 0.65
    static let minimumOverlapRatio: Double = 0.35
    static let maximumDurationDiffMs: Int = 6_000

    private static let versionQualifiers: [String] = [
        "dj", "remix", "live", "现场", "伴奏", "instrumental", "inst",
        "翻唱", "cover", "纯音乐", "慢摇", "变速", "sped up", "speed up",
        "吉他版", "钢琴版", "demo", "acoustic", "karaoke", "ktv", "消音",
        "rework", "bootleg", "mashup", "slowed", "nightcore"
    ]

    /// 规范化标题/歌手文本（小写、全角转半角、去除标点与多余空白）
    static func normalize(_ text: String) -> String {
        guard !text.isEmpty else { return "" }
        var out = ""
        out.reserveCapacity(text.count)
        var lastWasSpace = true

        for scalar in text.lowercased().unicodeScalars {
            // 全角 ASCII（0xFF01..0xFF5E）转半角
            let mapped: UnicodeScalar
            if scalar.value >= 0xFF01 && scalar.value <= 0xFF5E,
               let half = UnicodeScalar(scalar.value - 0xFEE0) {
                mapped = half
            } else if scalar.value == 0x3000 {
                mapped = " "
            } else {
                mapped = scalar
            }

            if CharacterSet.alphanumerics.contains(mapped) || isCJK(mapped) {
                out.unicodeScalars.append(mapped)
                lastWasSpace = false
            } else if CharacterSet.whitespacesAndNewlines.contains(mapped) || mapped == "-" || mapped == "_" {
                if !lastWasSpace {
                    out.append(" ")
                    lastWasSpace = true
                }
            }
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// 去除括号内的副标题或版本说明（如 `歌名 (Live)` -> `歌名`）
    static func stripParenthetical(_ text: String) -> String {
        var result = ""
        var depth = 0
        for ch in text {
            if ch == "(" || ch == "（" || ch == "[" || ch == "【" {
                depth += 1
            } else if ch == ")" || ch == "）" || ch == "]" || ch == "】" {
                if depth > 0 { depth -= 1 }
            } else if depth == 0 {
                result.append(ch)
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 提取标题中包含的版本标记集合（用于防止把普通版误匹配到 DJ / Live / 伴奏等版本）
    static func containsVersionQualifier(_ title: String) -> Set<String> {
        let lower = normalize(title)
        guard !lower.isEmpty else { return [] }
        var found = Set<String>()
        let tokens = Set(lower.split(separator: " ").map(String.init))

        for q in versionQualifiers {
            if q.unicodeScalars.contains(where: { isCJK($0) }) {
                if lower.contains(q) { found.insert(q) }
            } else if q.contains(" ") {
                if lower.contains(q) { found.insert(q) }
            } else {
                if tokens.contains(q) {
                    found.insert(q)
                } else if q.count >= 4 && lower.contains(q) {
                    found.insert(q)
                } else if q == "dj" && (lower.contains("dj版") || lower.contains("dj阿") || lower.hasPrefix("dj")) {
                    found.insert(q)
                }
            }
        }
        return found
    }

    /// 计算候选歌曲与目标歌曲的匹配得分（0.0 ~ 1.0；被拒收返回 0.0）
    static func scoreCandidate(
        targetTitle: String,
        targetArtist: String,
        targetDurationMs: Int,
        candidateTitle: String,
        candidateArtist: String,
        candidateDurationMs: Int
    ) -> Double {
        let normTargetTitle = normalize(targetTitle)
        let normCandTitle = normalize(candidateTitle)
        guard !normTargetTitle.isEmpty, !normCandTitle.isEmpty else { return 0 }

        // 版本标记严格过滤：候选有目标没有的版本标记 -> 直接拒收
        let targetQualifiers = containsVersionQualifier(targetTitle)
        let candQualifiers = containsVersionQualifier(candidateTitle)
        if !candQualifiers.subtracting(targetQualifiers).isEmpty {
            return 0
        }

        // 时长校验：双方都有效且差值 > 6s -> 直接拒收
        let hasBothDurations = targetDurationMs > 0 && candidateDurationMs > 0
        let durationDiff = hasBothDurations ? abs(targetDurationMs - candidateDurationMs) : 0
        if hasBothDurations && durationDiff > maximumDurationDiffMs {
            return 0
        }

        // 1. 歌名相似度 (权重 0.50)
        let titleScore: Double
        if normTargetTitle == normCandTitle {
            titleScore = 1.0
        } else {
            let strippedTarget = normalize(stripParenthetical(targetTitle))
            let strippedCand = normalize(stripParenthetical(candidateTitle))
            if !strippedTarget.isEmpty && strippedTarget == strippedCand {
                titleScore = 0.92
            } else {
                let dice = bigramDice(normTargetTitle, normCandTitle)
                let strippedDice = (!strippedTarget.isEmpty && !strippedCand.isEmpty)
                    ? bigramDice(strippedTarget, strippedCand)
                    : dice
                titleScore = max(dice, strippedDice)
            }
        }
        guard titleScore >= 0.45 else { return 0 }

        // 2. 歌手匹配度 (权重 0.30)
        let artistScore: Double
        let normTargetArtist = normalize(targetArtist)
        let normCandArtist = normalize(candidateArtist)
        if normTargetArtist.isEmpty || normCandArtist.isEmpty {
            artistScore = 0.5
        } else if normTargetArtist == normCandArtist {
            artistScore = 1.0
        } else {
            let targetParts = splitArtists(targetArtist)
            let candParts = splitArtists(candidateArtist)
            let exactHit = !targetParts.isDisjoint(with: candParts)
            if exactHit {
                artistScore = 0.95
            } else if normTargetArtist.contains(normCandArtist) || normCandArtist.contains(normTargetArtist) {
                artistScore = 0.85
            } else {
                artistScore = bigramDice(normTargetArtist, normCandArtist)
            }
        }

        // 3. 时长接近度 (权重 0.20)
        let durationScore: Double
        if !hasBothDurations {
            durationScore = 0.55
        } else if durationDiff <= 1_500 {
            durationScore = 1.0
        } else if durationDiff <= 3_000 {
            durationScore = 0.85
        } else if durationDiff <= 4_500 {
            durationScore = 0.65
        } else {
            durationScore = 0.40
        }

        return titleScore * 0.50 + artistScore * 0.30 + durationScore * 0.20
    }

    /// 抽样比较参考行级歌词与候选逐字歌词的正文重叠率（0.0 ~ 1.0）
    static func lyricTextOverlapRatio(reference: [LyricLine], candidate: [LyricLine]) -> Double {
        let refTexts = filterMeaningfulLyricLines(reference)
        let candTexts = filterMeaningfulLyricLines(candidate)
        guard !refTexts.isEmpty, !candTexts.isEmpty else { return 0 }

        let refBag = Set(refTexts.flatMap { charBigrams($0) })
        let candBag = Set(candTexts.flatMap { charBigrams($0) })
        if !refBag.isEmpty && !candBag.isEmpty {
            let intersection = refBag.intersection(candBag).count
            let bigramRatio = Double(2 * intersection) / Double(refBag.count + candBag.count)
            // 同时计算整行命中率，取较稳健的值
            let candSet = Set(candTexts)
            var matchedLines = 0
            let sampleStep = max(1, refTexts.count / 24)
            var sampled = 0
            for i in stride(from: 0, to: refTexts.count, by: sampleStep) {
                sampled += 1
                let r = refTexts[i]
                if candSet.contains(r) || candTexts.contains(where: { $0.contains(r) || r.contains($0) }) {
                    matchedLines += 1
                }
            }
            let lineRatio = sampled > 0 ? Double(matchedLines) / Double(sampled) : 0
            return max(bigramRatio, lineRatio)
        }

        let refChars = Set(refTexts.joined())
        let candChars = Set(candTexts.joined())
        guard !refChars.isEmpty, !candChars.isEmpty else { return 0 }
        return Double(2 * refChars.intersection(candChars).count) / Double(refChars.count + candChars.count)
    }

    // MARK: - Helpers

    private static func filterMeaningfulLyricLines(_ lines: [LyricLine]) -> [String] {
        var result: [String] = []
        result.reserveCapacity(lines.count)
        let metadataPrefixes = ["作词", "作曲", "编曲", "制作人", "混音", "母带", "录音", "统筹", "发行", "出品", "监制", "演唱"]
        for line in lines {
            let raw = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { continue }
            if metadataPrefixes.contains(where: { raw.hasPrefix($0) && (raw.contains(":") || raw.contains("：")) }) {
                continue
            }
            let compact = normalize(raw).replacingOccurrences(of: " ", with: "")
            guard compact.count >= 2 else { continue }
            result.append(compact)
        }
        return result
    }

    private static func splitArtists(_ raw: String) -> Set<String> {
        let separators = CharacterSet(charactersIn: "/&、,，;")
        let parts = raw.components(separatedBy: separators)
            .map { normalize($0) }
            .filter { !$0.isEmpty }
        return Set(parts)
    }

    private static func bigramDice(_ a: String, _ b: String) -> Double {
        let ca = a.replacingOccurrences(of: " ", with: "")
        let cb = b.replacingOccurrences(of: " ", with: "")
        if ca == cb { return 1.0 }
        guard !ca.isEmpty, !cb.isEmpty else { return 0 }
        if ca.count < 2 || cb.count < 2 {
            let sa = Set(ca)
            let sb = Set(cb)
            return Double(2 * sa.intersection(sb).count) / Double(sa.count + sb.count)
        }
        let ba = charBigrams(ca)
        let bb = charBigrams(cb)
        guard !ba.isEmpty, !bb.isEmpty else { return 0 }
        return Double(2 * ba.intersection(bb).count) / Double(ba.count + bb.count)
    }

    private static func charBigrams(_ s: String) -> Set<String> {
        let chars = Array(s)
        guard chars.count >= 2 else { return Set(chars.map(String.init)) }
        var set = Set<String>()
        set.reserveCapacity(chars.count - 1)
        for i in 0..<(chars.count - 1) {
            set.insert(String([chars[i], chars[i + 1]]))
        }
        return set
    }

    @inline(__always)
    private static func isCJK(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (0x4E00...0x9FFF).contains(v)
            || (0x3400...0x4DBF).contains(v)
            || (0x3040...0x30FF).contains(v)
            || (0xAC00...0xD7AF).contains(v)
    }
}

// MARK: - Kugou KRC Provider (Fallback Word-Level Lyric Source)

nonisolated enum KugouLyricsProvider: Sendable {
    private struct SearchResponse: Decodable, Sendable {
        let candidates: [Candidate]?
    }

    private struct Candidate: Decodable, Sendable {
        let id: String?
        let accesskey: String?
        let singer: String?
        let song: String?
        let duration: Int?
        let krctype: Int?
        let score: Int?
    }

    private struct DownloadResponse: Decodable, Sendable {
        let content: String?
    }

    struct KRCFetchResult: Sendable {
        let lines: [LyricLine]
        let rawKRC: String
        let embeddedTranslation: String?
        let embeddedRomanization: String?
    }

    private static let requestTimeout: TimeInterval = 3.5

    /// 从酷狗搜索并下载解密后的逐字 KRC 歌词（最多尝试前 2 个高分候选）
    static func fetchWordLyrics(
        context: LyricTrackContext,
        referenceLines: [LyricLine]? = nil
    ) async -> KRCFetchResult? {
        let title = context.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = context.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let keyword = artist.isEmpty ? title : "\(artist)-\(title)"
        var components = URLComponents(string: "https://lyrics.kugou.com/search")
        var queryItems = [
            URLQueryItem(name: "ver", value: "1"),
            URLQueryItem(name: "man", value: "yes"),
            URLQueryItem(name: "client", value: "pc"),
            URLQueryItem(name: "keyword", value: keyword)
        ]
        if context.durationMs > 0 {
            queryItems.append(URLQueryItem(name: "duration", value: String(context.durationMs)))
        }
        components?.queryItems = queryItems
        guard let searchURL = components?.url else { return nil }

        var searchReq = URLRequest(url: searchURL, timeoutInterval: requestTimeout)
        searchReq.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        guard let (searchData, searchResp) = try? await URLSession.shared.data(for: searchReq),
              (searchResp as? HTTPURLResponse)?.statusCode == 200,
              !Task.isCancelled,
              let decoded = try? JSONDecoder().decode(SearchResponse.self, from: searchData),
              let candidates = decoded.candidates, !candidates.isEmpty else {
            return nil
        }

        let ranked: [(candidate: Candidate, score: Double)] = candidates.compactMap { cand in
            guard let id = cand.id, !id.isEmpty,
                  let accesskey = cand.accesskey, !accesskey.isEmpty else { return nil }
            let score = LyricsMatchScorer.scoreCandidate(
                targetTitle: title,
                targetArtist: artist,
                targetDurationMs: context.durationMs,
                candidateTitle: cand.song ?? "",
                candidateArtist: cand.singer ?? "",
                candidateDurationMs: cand.duration ?? 0
            )
            guard score >= LyricsMatchScorer.minimumAcceptScore else { return nil }
            // 略微优先官方/高分 KRC
            let bonus = min(0.05, Double(cand.score ?? 0) / 2000.0)
            return (cand, score + bonus)
        }
        .sorted { $0.score > $1.score }

        guard !ranked.isEmpty else { return nil }

        for entry in ranked.prefix(2) {
            guard !Task.isCancelled,
                  let id = entry.candidate.id,
                  let accesskey = entry.candidate.accesskey else { continue }
            guard let krcText = await downloadAndDecryptKRC(id: id, accesskey: accesskey) else { continue }

            let parsed = LyricsService.shared.parseKRCWithMetadata(krc: krcText, translation: nil, romanization: nil)
            guard !parsed.lines.isEmpty, parsed.lines.contains(where: \.isWordSynced) else { continue }

            if let ref = referenceLines, !ref.isEmpty {
                let overlap = LyricsMatchScorer.lyricTextOverlapRatio(reference: ref, candidate: parsed.lines)
                if overlap < LyricsMatchScorer.minimumOverlapRatio {
                    continue
                }
            }

            return KRCFetchResult(
                lines: parsed.lines,
                rawKRC: krcText,
                embeddedTranslation: parsed.embeddedTranslation,
                embeddedRomanization: parsed.embeddedRomanization
            )
        }
        return nil
    }

    private static func downloadAndDecryptKRC(id: String, accesskey: String) async -> String? {
        var components = URLComponents(string: "https://lyrics.kugou.com/download")
        components?.queryItems = [
            URLQueryItem(name: "ver", value: "1"),
            URLQueryItem(name: "client", value: "pc"),
            URLQueryItem(name: "id", value: id),
            URLQueryItem(name: "accesskey", value: accesskey),
            URLQueryItem(name: "fmt", value: "krc"),
            URLQueryItem(name: "charset", value: "utf8")
        ]
        guard let downloadURL = components?.url else { return nil }

        var req = URLRequest(url: downloadURL, timeoutInterval: requestTimeout)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              !Task.isCancelled,
              let dlResp = try? JSONDecoder().decode(DownloadResponse.self, from: data),
              let contentB64 = dlResp.content, !contentB64.isEmpty,
              let rawKRCData = Data(base64Encoded: contentB64, options: .ignoreUnknownCharacters) else {
            return nil
        }

        return LyricsService.shared.decryptKRC(rawKRCData)
    }
}
