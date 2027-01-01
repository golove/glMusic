//
//  OIAPIUnblockSource.swift
//  glMusic
//
//  Created by glMusic on 1/1/27.
//

import Foundation
@preconcurrency import NeteaseCloudMusicAPI

/// 内置 OIAPI 酷我直链解灰音源（先拉取列表精准匹配候选与 `types` 下标，再升级 HTTPS 直链规避 ATS 拦截）
nonisolated struct OIAPIUnblockSource: NCMUnblockSource, Sendable {
    static let endpointURL = "https://oiapi.net/api/Kuwo"
    private static let requestTimeout: TimeInterval = 4.0

    let name = "OIAPI 酷我"
    let sourceType: UnblockSourceType = .httpUrl

    struct BitrateOption: Sendable, Equatable {
        let format: String
        let bitrate: Int
        let level: String
    }

    struct Candidate: Sendable, Equatable {
        let song: String
        let singer: String
        let url: String
        let durationSec: Int
        let format: String
        let bitrate: Int
        let types: [BitrateOption]

        static func parseCandidate(from data: Data) -> Candidate? {
            guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let payload = json["data"] as? [String: Any] else {
                return nil
            }
            return parseDictionary(payload)
        }

        static func parseSearchItems(from data: Data) -> [Candidate] {
            guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let dataObj = json["data"] as? [String: Any],
                  let items = dataObj["items"] as? [[String: Any]] else {
                return []
            }
            return items.compactMap { parseDictionary($0) }
        }

        private static func parseDictionary(_ payload: [String: Any]) -> Candidate? {
            let song = (payload["song"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !song.isEmpty else { return nil }
            let singer = (payload["singer"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let rawURL = (payload["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let format = ((payload["format"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let bitrate = parseInt(payload["bitrate"])
            let durationSec = parseInt(payload["time"])

            let types: [BitrateOption] = (payload["types"] as? [[String: Any]] ?? []).map { entry in
                BitrateOption(
                    format: ((entry["format"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                    bitrate: parseInt(entry["bitrate"]),
                    level: ((entry["level"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                )
            }

            return Candidate(
                song: song,
                singer: singer,
                url: rawURL,
                durationSec: durationSec,
                format: format,
                bitrate: bitrate,
                types: types
            )
        }

        private static func parseInt(_ raw: Any?) -> Int {
            if let intVal = raw as? Int {
                return max(0, intVal)
            }
            if let strVal = raw as? String, let parsed = Int(strVal.trimmingCharacters(in: .whitespaces)) {
                return max(0, parsed)
            }
            if let numVal = raw as? NSNumber {
                return max(0, numVal.intValue)
            }
            return 0
        }
    }

    /// 根据目标音质在歌曲真实 `types` 数组中查找 1-based `br` 下标（避免硬编码下标越界或误选 48k AAC）
    static func preferredBitrateIndices(in types: [BitrateOption], for quality: String) -> [Int?] {
        guard !types.isEmpty else { return [nil, 1] }
        let q = quality.lowercased()
        let indexed = types.enumerated()

        var picks: [Int?] = []
        func appendUnique(_ idx: Int?) {
            if !picks.contains(idx) {
                picks.append(idx)
            }
        }

        let flacIndex = indexed.first(where: { $0.element.format == "flac" }).map { $0.offset + 1 }
        let mp3320Index = indexed.first(where: { $0.element.format == "mp3" && $0.element.bitrate >= 300 }).map { $0.offset + 1 }
        let mp3128Index = indexed.first(where: { $0.element.format == "mp3" && $0.element.bitrate >= 120 && $0.element.bitrate < 200 }).map { $0.offset + 1 }

        switch q {
        case "flac", "lossless", "hires", "999", "740":
            if let flacIndex { appendUnique(flacIndex) }
            if let mp3320Index { appendUnique(mp3320Index) }
            appendUnique(nil)
        case "128", "128000", "standard":
            if let mp3128Index { appendUnique(mp3128Index) }
            appendUnique(nil)
        default:
            if let mp3320Index { appendUnique(mp3320Index) }
            appendUnique(nil)
        }

        return picks.isEmpty ? [nil] : picks
    }

    /// 将酷我等 HTTP 音频直链升级为 HTTPS，避免 macOS ATS 拦截（-1022）
    static func normalizePlayableURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("http://") {
            return "https://" + trimmed.dropFirst(7)
        }
        return trimmed
    }

    static func resolvedQualityLabel(candidate: Candidate, fallback: String) -> String {
        if candidate.format == "flac" || candidate.bitrate >= 700 {
            return "flac"
        }
        if candidate.bitrate >= 250 {
            return "320"
        }
        if candidate.bitrate > 0 {
            return "128"
        }
        return fallback
    }

    func match(id: Int, title: String?, artist: String?, quality: String) async throws -> UnblockResult {
        let cleanTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanArtist = artist?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !cleanTitle.isEmpty else {
            return UnblockResult(url: "", quality: quality, platform: name)
        }

        let keyword = cleanArtist.isEmpty ? cleanTitle : "\(cleanTitle) \(cleanArtist)"

        // Step 1: 一次列表请求获取前 10 首候选及其真实 types 数组，大幅减少请求次数
        if let listData = await fetchData(queryItems: [URLQueryItem(name: "msg", value: keyword)]) {
            let items = Candidate.parseSearchItems(from: listData)
            let ranked = items.enumerated().compactMap { offset, cand -> (rank: Int, candidate: Candidate, score: Double)? in
                let score = LyricsMatchScorer.scoreCandidate(
                    targetTitle: cleanTitle,
                    targetArtist: cleanArtist,
                    targetDurationMs: 0,
                    candidateTitle: cand.song,
                    candidateArtist: cand.singer,
                    candidateDurationMs: 0
                )
                guard score >= LyricsMatchScorer.minimumAcceptScore else { return nil }
                return (offset + 1, cand, score)
            }
            .sorted { $0.score > $1.score }
            .prefix(3)

            for entry in ranked {
                let indices = Self.preferredBitrateIndices(in: entry.candidate.types, for: quality)
                for brIndex in indices {
                    try Task.checkCancellation()
                    if let resolved = await resolveSingle(keyword: keyword, rank: entry.rank, brIndex: brIndex, fallbackQuality: quality) {
                        return resolved
                    }
                }
            }
        }

        // Step 2: 列表未返回时兜底直接请求 n=1（不传 br）
        if let fallback = await resolveSingleWithCandidate(keyword: keyword, rank: 1, brIndex: nil, fallbackQuality: quality),
           LyricsMatchScorer.scoreCandidate(
               targetTitle: cleanTitle,
               targetArtist: cleanArtist,
               targetDurationMs: 0,
               candidateTitle: fallback.candidate.song,
               candidateArtist: fallback.candidate.singer,
               candidateDurationMs: 0
           ) >= LyricsMatchScorer.minimumAcceptScore {
            return fallback.result
        }

        return UnblockResult(url: "", quality: quality, platform: name)
    }

    private func resolveSingle(
        keyword: String,
        rank: Int,
        brIndex: Int?,
        fallbackQuality: String
    ) async -> UnblockResult? {
        await resolveSingleWithCandidate(keyword: keyword, rank: rank, brIndex: brIndex, fallbackQuality: fallbackQuality)?.result
    }

    private func resolveSingleWithCandidate(
        keyword: String,
        rank: Int,
        brIndex: Int?,
        fallbackQuality: String
    ) async -> (candidate: Candidate, result: UnblockResult)? {
        var items = [
            URLQueryItem(name: "msg", value: keyword),
            URLQueryItem(name: "n", value: String(rank))
        ]
        if let brIndex {
            items.append(URLQueryItem(name: "br", value: String(brIndex)))
        }
        guard let data = await fetchData(queryItems: items),
              let candidate = Candidate.parseCandidate(from: data) else {
            return nil
        }

        let normalized = Self.normalizePlayableURL(candidate.url)
        let lower = normalized.lowercased()
        guard lower.hasPrefix("https://") || lower.hasPrefix("http://") else {
            return nil
        }

        let label = Self.resolvedQualityLabel(candidate: candidate, fallback: fallbackQuality)
        return (candidate, UnblockResult(url: normalized, quality: label, platform: name))
    }

    private func fetchData(queryItems: [URLQueryItem]) async -> Data? {
        guard var components = URLComponents(string: Self.endpointURL) else { return nil }
        components.queryItems = queryItems
        guard let url = components.url else { return nil }

        var request = URLRequest(url: url, timeoutInterval: Self.requestTimeout)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              !data.isEmpty else {
            return nil
        }
        return data
    }
}
