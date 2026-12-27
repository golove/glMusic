//
//  SmartUnblockSources.swift
//  glMusic-ios
//
//  Created by go love on 12/12/26.
//

import Foundation
@preconcurrency import NeteaseCloudMusicAPI

// MARK: - Track Metadata Context for Duration-Aware Matching

nonisolated enum UnblockMatchingHelper {
    private static let negativeKeywords: [String] = [
        "翻唱", "cover", "伴奏", "伴奏带", "伴奏版", "ktv",
        "片段", "试听", "截取", "剪辑", "原声带",
        "dj", "慢摇", "电音", "remix",
        "3d", "环绕", "变速", "变调", "降调", "升调",
        "女声版", "男声版", "儿童版", "纯音乐", "铃声", "抖音",
    ]

    static func cleanText(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        var parenDepth = 0

        for ch in text {
            switch ch {
            case "(", "（", "[", "【", "{", "<", "《":
                parenDepth += 1
            case ")", "）", "]", "】", "}", ">", "》":
                if parenDepth > 0 {
                    parenDepth -= 1
                }
            default:
                if parenDepth == 0 && (ch.isLetter || ch.isNumber) {
                    out.append(ch.lowercased())
                }
            }
        }
        return out
    }

    static func hasNegativeKeyword(_ text: String) -> Bool {
        let lower = text.lowercased()
        return negativeKeywords.contains { lower.contains($0) }
    }

    static func isMatch(
        candidateTitle: String,
        candidateArtist: String,
        candidateDurationSec: Int,
        targetTitle: String,
        targetArtist: String,
        targetDurationSec: Int
    ) -> Bool {
        // 1. Reject covers, instrumentals, DJ remixes, and short clips
        if hasNegativeKeyword(candidateTitle) || hasNegativeKeyword(candidateArtist) {
            return false
        }

        // 2. Artist verification (supports multi-artist strings separated by / , 、 &)
        let candArtistClean = cleanText(candidateArtist)
        let targetArtistClean = cleanText(targetArtist)
        if !targetArtistClean.isEmpty && !candArtistClean.isEmpty {
            let directOverlap = candArtistClean.contains(targetArtistClean)
                || targetArtistClean.contains(candArtistClean)
            if !directOverlap {
                let targetParts = targetArtist
                    .components(separatedBy: CharacterSet(charactersIn: "/,、&"))
                    .map(cleanText)
                    .filter { !$0.isEmpty }
                let partOverlap = targetParts.contains { candArtistClean.contains($0) || $0.contains(candArtistClean) }
                if !partOverlap {
                    return false
                }
            }
        }

        // 3. Title verification
        let candTitleClean = cleanText(candidateTitle)
        let targetTitleClean = cleanText(targetTitle)
        if !targetTitleClean.isEmpty && !candTitleClean.isEmpty {
            if candTitleClean != targetTitleClean
                && !candTitleClean.hasPrefix(targetTitleClean)
                && !targetTitleClean.hasPrefix(candTitleClean) {
                return false
            }
        }

        // 4. Duration verification (within ±12s tolerance)
        if targetDurationSec > 0 && candidateDurationSec > 0 {
            if abs(candidateDurationSec - targetDurationSec) > 12 {
                return false
            }
        }

        return true
    }

    static func intValue(_ any: Any?) -> Int? {
        if let v = any as? Int { return v }
        if let v = any as? Double { return Int(v) }
        if let v = any as? String { return Int(v.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }
}

// MARK: - Smart Kuwo Multi-Resolver Source (ported from glMusicRust)

nonisolated final class SmartKuwoUnblockSource: NCMUnblockSource, @unchecked Sendable {
    let name: String
    let sourceType: UnblockSourceType = .httpUrl
    private let expectedDurationSeconds: Int

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 8
        return URLSession(configuration: config)
    }()

    init(name: String = "酷我智能匹配", expectedDurationSeconds: Int = 0) {
        self.name = name
        self.expectedDurationSeconds = expectedDurationSeconds
    }

    func match(id: Int, title: String?, artist: String?, quality: String) async throws -> UnblockResult {
        let trimmedTitle = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            return UnblockResult(url: "", quality: quality, platform: name)
        }
        let trimmedArtist = (artist ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. Precision match via oiapi.net Kuwo resolver + rid resolution
        if let url = await tryMatchOiapi(
            title: trimmedTitle,
            artist: trimmedArtist,
            expectedDurationSec: expectedDurationSeconds,
            quality: quality
        ) {
            return UnblockResult(url: url, quality: quality, platform: "\(name)(oiapi)")
        }

        // 2. Direct search on Kuwo with anti-cover & duration verification
        if let url = await tryMatchKuwoSearch(
            title: trimmedTitle,
            artist: trimmedArtist,
            expectedDurationSec: expectedDurationSeconds,
            quality: quality
        ) {
            return UnblockResult(url: url, quality: quality, platform: "\(name)(kw)")
        }

        return UnblockResult(url: "", quality: quality, platform: name)
    }

    // MARK: - Resolution Pipeline

    private func tryMatchOiapi(
        title: String,
        artist: String,
        expectedDurationSec: Int,
        quality: String
    ) async -> String? {
        let keyword = "\(title) \(artist)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard let encodedKw = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }

        let br: String
        switch quality {
        case "flac", "lossless", "hires", "999", "740": br = "1"
        case "128", "128000", "standard": br = "7"
        default: br = "5"
        }

        for n in 1...5 {
            guard let url = URL(string: "https://oiapi.net/api/Kuwo?msg=\(encodedKw)&n=\(n)&br=\(br)") else {
                continue
            }
            var request = URLRequest(url: url)
            request.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64)", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 4

            guard let (data, response) = try? await session.data(for: request),
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let dataDict = json["data"] as? [String: Any] else {
                continue
            }

            let candSong = dataDict["song"] as? String ?? ""
            let candSinger = dataDict["singer"] as? String ?? ""
            let candTime = UnblockMatchingHelper.intValue(dataDict["time"]) ?? 0

            guard UnblockMatchingHelper.isMatch(
                candidateTitle: candSong,
                candidateArtist: candSinger,
                candidateDurationSec: candTime,
                targetTitle: title,
                targetArtist: artist,
                targetDurationSec: expectedDurationSec
            ) else {
                continue
            }

            if let rawRid = dataDict["id"] ?? dataDict["rid"] {
                let ridStr = "\(rawRid)"
                if !ridStr.isEmpty, let resolved = await resolveKuwoRID(ridStr, quality: quality) {
                    return resolved
                }
            }

            if let directURL = dataDict["url"] as? String,
               directURL.hasPrefix("http://") || directURL.hasPrefix("https://") {
                return directURL
            }
        }

        return nil
    }

    private func tryMatchKuwoSearch(
        title: String,
        artist: String,
        expectedDurationSec: Int,
        quality: String
    ) async -> String? {
        let keyword = "\(title) \(artist)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard let encodedKw = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "http://search.kuwo.cn/r.s?client=kt&all=\(encodedKw)&pn=0&rn=12&ft=music&encoding=utf8&rformat=json") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 4

        guard let (data, _) = try? await session.data(for: request),
              let rawText = String(data: data, encoding: .utf8) else {
            return nil
        }

        let fixedJSON = rawText
            .replacingOccurrences(of: "'", with: "\"")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&apos;", with: "'")

        guard let fixedData = fixedJSON.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: fixedData)) as? [String: Any],
              let abslist = json["abslist"] as? [[String: Any]] else {
            return nil
        }

        for item in abslist {
            let candSong = item["SONGNAME"] as? String ?? ""
            let candSinger = item["ARTIST"] as? String ?? ""
            let candTime = UnblockMatchingHelper.intValue(item["DURATION"]) ?? 0

            guard UnblockMatchingHelper.isMatch(
                candidateTitle: candSong,
                candidateArtist: candSinger,
                candidateDurationSec: candTime,
                targetTitle: title,
                targetArtist: artist,
                targetDurationSec: expectedDurationSec
            ) else {
                continue
            }

            if let rid = item["MUSICRID"] as? String, !rid.isEmpty,
               let resolved = await resolveKuwoRID(rid, quality: quality) {
                return resolved
            }
        }

        return nil
    }

    private func resolveKuwoRID(_ rid: String, quality: String) async -> String? {
        let cleanRid = rid.hasPrefix("MUSIC_") ? String(rid.dropFirst("MUSIC_".count)) : rid
        let br: String
        switch quality {
        case "flac", "lossless", "hires", "999", "740": br = "2000kflac"
        case "128", "128000", "standard": br = "128kmp3"
        default: br = "320kmp3"
        }

        // 1. Kuwo mobile APK conversion API
        if let mobiURL = URL(string: "http://nmobi.kuwo.cn/mobi.s?f=web&user=0&source=kwplayerhd_ar_1.1.4.5_tianbao_T1A_qirui.apk&type=convert_url_with_sign&rid=\(cleanRid)&br=\(br)") {
            var req = URLRequest(url: mobiURL)
            req.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64)", forHTTPHeaderField: "User-Agent")
            req.timeoutInterval = 4
            if let (data, resp) = try? await session.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200..<300).contains(http.statusCode),
               let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
               UnblockMatchingHelper.intValue(json["code"]) == 200,
               let playUrl = (json["data"] as? [String: Any])?["url"] as? String,
               playUrl.hasPrefix("http://") || playUrl.hasPrefix("https://") {
                return playUrl
            }
        }

        // 2. Kuwo anti.s conversion API
        if let antiURL = URL(string: "http://antiserver.kuwo.cn/anti.s?type=convert_url&rid=MUSIC_\(cleanRid)&format=mp3&response=url") {
            var req = URLRequest(url: antiURL)
            req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            req.timeoutInterval = 3
            if let (data, resp) = try? await session.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200..<300).contains(http.statusCode),
               let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               text.hasPrefix("http://") || text.hasPrefix("https://") {
                return text
            }
        }

        // 3. Fallback resolver
        let q: String
        switch quality {
        case "flac", "lossless", "hires", "999", "740": q = "flac"
        case "128", "128000", "standard": q = "128k"
        default: q = "320k"
        }
        if let fallbackURL = URL(string: "https://c.wwwweb.top/music/url") {
            var req = URLRequest(url: fallbackURL)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            req.timeoutInterval = 4
            let body: [String: Any] = ["source": "kw", "musicId": cleanRid, "quality": q]
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
            if let (data, _) = try? await session.data(for: req),
               let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
               UnblockMatchingHelper.intValue(json["code"]) == 200,
               let playUrl = json["url"] as? String,
               playUrl.hasPrefix("http://") || playUrl.hasPrefix("https://") {
                return playUrl
            }
        }

        return nil
    }
}

// MARK: - NetEase Official Outer CDN Redirect Check

nonisolated final class OuterCDNUnblockSource: NCMUnblockSource, @unchecked Sendable {
    let name: String = "网易云外链探测"
    let sourceType: UnblockSourceType = .httpUrl

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4
        return URLSession(configuration: config)
    }()

    func match(id: Int, title: String?, artist: String?, quality: String) async throws -> UnblockResult {
        guard let url = URL(string: "https://music.163.com/song/media/outer/url?id=\(id).mp3") else {
            return UnblockResult(url: "", quality: quality, platform: name)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")

        let (_, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse,
           (200..<300).contains(http.statusCode),
           let finalURL = http.url?.absoluteString,
           !finalURL.contains("/404") {
            return UnblockResult(url: finalURL, quality: "128", platform: name)
        }
        return UnblockResult(url: "", quality: quality, platform: name)
    }
}

// MARK: - Verified Unblock Matching (synced with macOS glMusic)

extension UnblockManager {
    /// 按优先级尝试所有音源，validator 不通过（如无效链接或试听片段）则继续下一个
    nonisolated func matchVerified(
        id: Int,
        title: String? = nil,
        artist: String? = nil,
        quality: String = "320",
        validator: @Sendable (String) async -> Bool
    ) async -> UnblockResult? {
        for source in sources {
            do {
                let result = try await source.match(id: id, title: title, artist: artist, quality: quality)
                if !result.url.isEmpty, await validator(result.url) {
                    return result
                }
            } catch {
                continue
            }
        }
        return nil
    }
}
