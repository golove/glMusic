//
//  MusicModels.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import Foundation

// MARK: - URL & Formatting Helpers

enum NCMFormatters {
    static func httpsURL(from raw: String?) -> URL? {
        guard var raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        if raw.hasPrefix("http://") {
            raw = "https://" + raw.dropFirst("http://".count)
        }
        return URL(string: raw)
    }

    static func thumbnailURL(from raw: String?, width: Int = 400, height: Int? = nil) -> URL? {
        guard let url = httpsURL(from: raw) else { return nil }
        let h = height ?? width
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        var queryItems = components?.queryItems ?? []
        if !queryItems.contains(where: { $0.name == "param" }) {
            queryItems.append(URLQueryItem(name: "param", value: "\(width)y\(h)"))
            components?.queryItems = queryItems
        }
        return components?.url ?? url
    }

    static func formatCount(_ count: Int) -> String {
        if count >= 100_000_000 {
            return String(format: "%.1f亿", Double(count) / 100_000_000.0)
        } else if count >= 10_000 {
            return "\(count / 10_000)万"
        }
        return "\(count)"
    }

    static func formatDuration(ms: Int) -> String {
        let totalSeconds = max(0, ms / 1000)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    static func formatSeconds(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func formatDate(ms: Int) -> String {
        guard ms > 0 else { return "" }
        let date = Date(timeIntervalSince1970: Double(ms) / 1000.0)
        return dateFormatter.string(from: date)
    }

    static func intValue(_ any: Any?) -> Int? {
        if let intVal = any as? Int { return intVal }
        if let doubleVal = any as? Double { return Int(doubleVal) }
        if let strVal = any as? String { return Int(strVal) }
        return nil
    }
}

// MARK: - Banner

struct NCMBanner: Identifiable, Hashable, Sendable {
    let id: String
    let imageUrlString: String
    let typeTitle: String
    let titleColor: String
    let targetId: Int
    let targetType: Int
    let urlString: String?

    var imageURL: URL? {
        NCMFormatters.httpsURL(from: imageUrlString)
    }

    init?(dict: [String: Any], index: Int) {
        let img = (dict["imageUrl"] as? String)
            ?? (dict["pic"] as? String)
            ?? ""
        guard !img.isEmpty else { return nil }

        let targetId = NCMFormatters.intValue(dict["targetId"]) ?? 0
        let targetType = NCMFormatters.intValue(dict["targetType"]) ?? 0
        let bannerId = (dict["bannerId"] as? String) ?? "\(targetType)-\(targetId)-\(index)"

        self.id = bannerId
        self.imageUrlString = img
        self.typeTitle = dict["typeTitle"] as? String ?? ""
        self.titleColor = dict["titleColor"] as? String ?? "red"
        self.targetId = targetId
        self.targetType = targetType
        self.urlString = dict["url"] as? String
    }
}

// MARK: - Song

struct NCMSong: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let artistsText: String
    let primaryArtistId: Int?
    let albumName: String
    let albumId: Int
    let coverUrlString: String
    let durationMs: Int
    let mvId: Int
    let fee: Int
    let reason: String?
    let localTrackUUID: UUID?
    let localFileURL: URL?
    let localArtworkData: Data?
    let sourceSongId: Int?

    var coverURL: URL? {
        NCMFormatters.thumbnailURL(from: coverUrlString, width: 300)
    }

    var artworkLargeURL: URL? {
        NCMFormatters.thumbnailURL(from: coverUrlString, width: 800)
    }

    var durationFormatted: String {
        NCMFormatters.formatDuration(ms: durationMs)
    }

    var isVIPOnly: Bool {
        fee == 1 && localFileURL == nil
    }

    var isLocal: Bool {
        localFileURL != nil
    }

    var onlineSongId: Int? {
        if id > 0 { return id }
        if let sourceSongId, sourceSongId > 0 { return sourceSongId }
        return nil
    }

    init(
        id: Int,
        name: String,
        artistsText: String,
        primaryArtistId: Int? = nil,
        albumName: String,
        albumId: Int = 0,
        coverUrlString: String = "",
        durationMs: Int = 0,
        mvId: Int = 0,
        fee: Int = 0,
        reason: String? = nil,
        localTrackUUID: UUID? = nil,
        localFileURL: URL? = nil,
        localArtworkData: Data? = nil,
        sourceSongId: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.artistsText = artistsText
        self.primaryArtistId = primaryArtistId
        self.albumName = albumName
        self.albumId = albumId
        self.coverUrlString = coverUrlString
        self.durationMs = durationMs
        self.mvId = mvId
        self.fee = fee
        self.reason = reason
        self.localTrackUUID = localTrackUUID
        self.localFileURL = localFileURL
        self.localArtworkData = localArtworkData
        self.sourceSongId = sourceSongId
    }

    init?(dict: [String: Any]) {
        // personalizedNewsong wraps song payload inside "song"
        let outerPic = dict["picUrl"] as? String
        let songDict = (dict["song"] as? [String: Any]) ?? dict

        guard let id = NCMFormatters.intValue(songDict["id"]), id > 0 else {
            return nil
        }

        let name = (songDict["name"] as? String) ?? (dict["name"] as? String) ?? "未知歌曲"

        let artistList = (songDict["ar"] as? [[String: Any]])
            ?? (songDict["artists"] as? [[String: Any]])
            ?? []
        let artists = artistList.compactMap { $0["name"] as? String }.joined(separator: " / ")
        let firstArtistId = artistList.compactMap { NCMFormatters.intValue($0["id"]) }.first(where: { $0 > 0 })

        let albumDict = (songDict["al"] as? [String: Any])
            ?? (songDict["album"] as? [String: Any])
        let albumName = albumDict?["name"] as? String ?? ""
        let albumId = NCMFormatters.intValue(albumDict?["id"]) ?? 0
        let cover = (albumDict?["picUrl"] as? String)
            ?? outerPic
            ?? (songDict["picUrl"] as? String)
            ?? ""

        let duration = NCMFormatters.intValue(songDict["dt"])
            ?? NCMFormatters.intValue(songDict["duration"])
            ?? 0
        let mvId = NCMFormatters.intValue(songDict["mv"])
            ?? NCMFormatters.intValue(songDict["mvid"])
            ?? 0
        let fee = NCMFormatters.intValue(songDict["fee"]) ?? 0
        let reason = (songDict["reason"] as? String) ?? (dict["reason"] as? String)

        self.id = id
        self.name = name
        self.artistsText = artists.isEmpty ? "未知歌手" : artists
        self.primaryArtistId = firstArtistId
        self.albumName = albumName
        self.albumId = albumId
        self.coverUrlString = cover
        self.durationMs = duration
        self.mvId = mvId
        self.fee = fee
        self.reason = reason
        self.localTrackUUID = nil
        self.localFileURL = nil
        self.localArtworkData = nil
        self.sourceSongId = nil
    }
}

// MARK: - Playlist & Toplist

struct ToplistTrackPreview: Hashable, Sendable {
    let first: String
    let second: String
}

struct NCMPlaylist: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let coverUrlString: String
    let playCount: Int
    let trackCount: Int
    let copywriter: String?
    let description: String?
    let creatorName: String?
    let tags: [String]
    let updateFrequency: String?
    let tracksPreview: [ToplistTrackPreview]
    let updateTimeMs: Int

    var coverURL: URL? {
        NCMFormatters.thumbnailURL(from: coverUrlString, width: 400)
    }

    var coverLargeURL: URL? {
        NCMFormatters.thumbnailURL(from: coverUrlString, width: 800)
    }

    init?(dict: [String: Any]) {
        guard let id = NCMFormatters.intValue(dict["id"]), id > 0 else {
            return nil
        }

        let name = dict["name"] as? String ?? "未知歌单"
        let cover = (dict["coverImgUrl"] as? String)
            ?? (dict["picUrl"] as? String)
            ?? ""
        let playCount = NCMFormatters.intValue(dict["playCount"])
            ?? NCMFormatters.intValue(dict["playcount"])
            ?? 0
        let trackCount = NCMFormatters.intValue(dict["trackCount"]) ?? 0
        let copywriter = dict["copywriter"] as? String
        let description = dict["description"] as? String
        let creator = (dict["creator"] as? [String: Any])?["nickname"] as? String
        let tags = dict["tags"] as? [String] ?? []
        let updateFrequency = dict["updateFrequency"] as? String

        var previews: [ToplistTrackPreview] = []
        if let tracks = dict["tracks"] as? [[String: Any]] {
            for item in tracks {
                if let first = item["first"] as? String,
                   let second = item["second"] as? String {
                    previews.append(ToplistTrackPreview(first: first, second: second))
                }
            }
        }

        self.id = id
        self.name = name
        self.coverUrlString = cover
        self.playCount = playCount
        self.trackCount = trackCount
        self.copywriter = copywriter
        self.description = description
        self.creatorName = creator
        self.tags = tags
        self.updateFrequency = updateFrequency
        self.tracksPreview = previews
        self.updateTimeMs = NCMFormatters.intValue(dict["updateTime"])
            ?? NCMFormatters.intValue(dict["createTime"]) ?? 0
    }
}

// MARK: - Album

struct NCMAlbum: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let artistId: Int?
    let artistName: String
    let coverUrlString: String
    let publishTimeMs: Int
    let size: Int
    let company: String?
    let description: String?

    var coverURL: URL? {
        NCMFormatters.thumbnailURL(from: coverUrlString, width: 400)
    }

    var coverLargeURL: URL? {
        NCMFormatters.thumbnailURL(from: coverUrlString, width: 800)
    }

    var publishDateText: String {
        NCMFormatters.formatDate(ms: publishTimeMs)
    }

    init?(dict: [String: Any]) {
        guard let id = NCMFormatters.intValue(dict["id"]), id > 0 else {
            return nil
        }

        let name = dict["name"] as? String ?? "未知专辑"
        let artistDict = dict["artist"] as? [String: Any]
        let artistSingle = artistDict?["name"] as? String
        let artistSingleId = NCMFormatters.intValue(artistDict?["id"])
        let artistList = dict["artists"] as? [[String: Any]]
        let artistArray = artistList?
            .compactMap { $0["name"] as? String }
            .joined(separator: " / ")
        let firstArtistId = artistList?.compactMap { NCMFormatters.intValue($0["id"]) }.first(where: { $0 > 0 })
        let artistName = (artistArray?.isEmpty == false ? artistArray : artistSingle) ?? "未知歌手"

        let cover = (dict["picUrl"] as? String)
            ?? (dict["blurPicUrl"] as? String)
            ?? ""
        let publishTime = NCMFormatters.intValue(dict["publishTime"]) ?? 0
        let size = NCMFormatters.intValue(dict["size"]) ?? 0
        let company = dict["company"] as? String
        let description = dict["description"] as? String

        self.id = id
        self.name = name
        self.artistId = (artistSingleId ?? 0) > 0 ? artistSingleId : firstArtistId
        self.artistName = artistName
        self.coverUrlString = cover
        self.publishTimeMs = publishTime
        self.size = size
        self.company = company
        self.description = description
    }
}

// MARK: - Playlist Category

struct NCMPlaylistCategory: Identifiable, Hashable, Sendable {
    var id: String { name }
    let name: String
    let category: Int
    let isHot: Bool

    init?(dict: [String: Any]) {
        guard let name = dict["name"] as? String, !name.isEmpty else { return nil }
        self.name = name
        self.category = NCMFormatters.intValue(dict["category"]) ?? 0
        self.isHot = (dict["hot"] as? Bool) ?? false
    }
}

// MARK: - Artist

struct NCMArtist: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let aliasText: String
    let avatarUrlString: String
    let albumSize: Int
    let musicSize: Int
    let mvSize: Int

    var avatarURL: URL? {
        NCMFormatters.thumbnailURL(from: avatarUrlString, width: 300)
    }

    init?(dict: [String: Any]) {
        guard let id = NCMFormatters.intValue(dict["id"]), id > 0 else {
            return nil
        }

        let name = dict["name"] as? String ?? "未知歌手"
        let aliases = dict["alias"] as? [String] ?? []
        let avatar = (dict["picUrl"] as? String)
            ?? (dict["img1v1Url"] as? String)
            ?? (dict["avatar"] as? String)
            ?? ""

        self.id = id
        self.name = name
        self.aliasText = aliases.joined(separator: " / ")
        self.avatarUrlString = avatar
        self.albumSize = NCMFormatters.intValue(dict["albumSize"]) ?? 0
        self.musicSize = NCMFormatters.intValue(dict["musicSize"]) ?? 0
        self.mvSize = NCMFormatters.intValue(dict["mvSize"]) ?? 0
    }
}

// MARK: - Search

struct NCMHotSearchItem: Identifiable, Hashable, Sendable {
    var id: String { "\(rank)-\(searchWord)" }
    let rank: Int
    let searchWord: String
    let score: Int
    let content: String
    let iconType: Int

    var isHot: Bool { iconType == 1 }
    var isUp: Bool { iconType == 5 }

    init?(dict: [String: Any], rank: Int) {
        let word = (dict["searchWord"] as? String)
            ?? (dict["first"] as? String)
            ?? ""
        guard !word.isEmpty else { return nil }

        self.rank = rank
        self.searchWord = word
        self.score = NCMFormatters.intValue(dict["score"]) ?? 0
        self.content = dict["content"] as? String ?? ""
        self.iconType = NCMFormatters.intValue(dict["iconType"]) ?? 0
    }
}

struct NCMSearchSuggestion: Identifiable, Hashable, Sendable {
    var id: String { "\(keyword)-\(category)" }
    let keyword: String
    let category: String

    init?(dict: [String: Any]) {
        guard let keyword = dict["keyword"] as? String, !keyword.isEmpty else {
            return nil
        }
        self.keyword = keyword
        let type = NCMFormatters.intValue(dict["type"]) ?? 0
        switch type {
        case 1: self.category = "单曲"
        case 10: self.category = "专辑"
        case 100: self.category = "歌手"
        case 1000: self.category = "歌单"
        default: self.category = "相关"
        }
    }

    init(keyword: String, category: String = "相关") {
        self.keyword = keyword
        self.category = category
    }
}

// MARK: - Lyrics

struct NCMLyricWord: Hashable, Sendable {
    let text: String
    let start: TimeInterval
    let duration: TimeInterval
}

struct NCMLyricLine: Identifiable, Hashable, Sendable {
    let id: Int
    let time: TimeInterval?
    let text: String
    let translation: String?
    // Per-word timing from yrc when available (2026-12-21); nil for plain LRC.
    var words: [NCMLyricWord]? = nil
}

nonisolated struct NCMRawLyrics: Codable, Equatable, Sendable {
    let lrc: String
    let tlyric: String?
    var yrc: String? = nil

    var trimmedLrc: String {
        lrc.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isEmpty: Bool {
        trimmedLrc.isEmpty
    }

    func toPayload() -> NCMLyricPayload {
        if let yrc, !yrc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let payload = NCMLyricParser.parseYRC(yrc, tlyric: tlyric) {
            return payload
        }
        guard !isEmpty else { return .empty }
        return NCMLyricParser.parse(lrc: trimmedLrc, tlyric: tlyric)
    }
}

struct NCMLyricPayload: Equatable, Sendable {
    let lines: [NCMLyricLine]
    let isTimeSynced: Bool

    static let empty = NCMLyricPayload(lines: [], isTimeSynced: false)
}

nonisolated enum NCMLyricParser {
    private static let timestampRegex = try? NSRegularExpression(
        pattern: #"\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]"#
    )
    private static let anyTagRegex = try? NSRegularExpression(pattern: #"\[[^\]]*\]"#)

    static func parse(lrc: String, tlyric: String? = nil) -> NCMLyricPayload {
        let primaryEntries = extractTimedEntries(from: lrc)
        if !primaryEntries.isEmpty {
            let translationEntries = tlyric.map(extractTimedEntries(from:)) ?? []
            let merged = merge(primary: primaryEntries, translations: translationEntries)
            return NCMLyricPayload(lines: merged, isTimeSynced: true)
        }

        let plainLines = lrc
            .components(separatedBy: .newlines)
            .map { stripTags(from: $0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .enumerated()
            .map { NCMLyricLine(id: $0.offset, time: nil, text: $0.element, translation: nil) }

        return NCMLyricPayload(lines: plainLines, isTimeSynced: false)
    }

    // YRC format: [lineStartMs,lineDurationMs](wordStartMs,wordDurationMs,0)字...
    // Lines may be preceded by JSON metadata lines, which are skipped.
    static func parseYRC(_ yrc: String, tlyric: String? = nil) -> NCMLyricPayload? {
        let lineRegex = try? NSRegularExpression(pattern: #"^\[(\d+),(\d+)\](.*)$"#)
        let wordRegex = try? NSRegularExpression(pattern: #"\((\d+),(\d+),\d+\)([^(]*)"#)
        guard let lineRegex, let wordRegex else { return nil }
        var lines: [NCMLyricLine] = []
        for rawLine in yrc.components(separatedBy: .newlines) {
            let ns = rawLine as NSString
            guard let m = lineRegex.firstMatch(in: rawLine, range: NSRange(location: 0, length: ns.length)),
                  let startMs = Double(ns.substring(with: m.range(at: 1))) else { continue }
            let rest = ns.substring(with: m.range(at: 3))
            let restNS = rest as NSString
            var words: [NCMLyricWord] = []
            var text = ""
            for wm in wordRegex.matches(in: rest, range: NSRange(location: 0, length: restNS.length)) {
                guard let wStart = Double(restNS.substring(with: wm.range(at: 1))),
                      let wDur = Double(restNS.substring(with: wm.range(at: 2))) else { continue }
                let wText = restNS.substring(with: wm.range(at: 3))
                if wText.isEmpty { continue }
                words.append(NCMLyricWord(text: wText, start: wStart / 1000, duration: wDur / 1000))
                text += wText
            }
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            lines.append(NCMLyricLine(id: lines.count, time: startMs / 1000, text: trimmed, translation: nil, words: words))
        }
        guard lines.count >= 3 else { return nil }
        if let tlyric {
            let translations = extractTimedEntries(from: tlyric)
            if !translations.isEmpty {
                lines = lines.map { line in
                    guard let t = line.time else { return line }
                    let match = translations.min(by: { abs($0.time - t) < abs($1.time - t) })
                    if let match, abs(match.time - t) < 1.0 {
                        return NCMLyricLine(id: line.id, time: line.time, text: line.text, translation: match.text, words: line.words)
                    }
                    return line
                }
            }
        }
        return NCMLyricPayload(lines: lines, isTimeSynced: true)
    }

    static func activeLineIndex(at currentTime: TimeInterval, in lines: [NCMLyricLine]) -> Int? {
        guard !lines.isEmpty else { return nil }
        var low = 0
        var high = lines.count - 1
        var result: Int?

        while low <= high {
            let mid = (low + high) / 2
            guard let lineTime = lines[mid].time else {
                return nil
            }
            if lineTime <= currentTime + 0.12 {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result
    }

    static func pickBestMatchingSong(
        forTitle title: String,
        artist: String,
        durationMs: Int,
        from candidates: [NCMSong]
    ) -> NCMSong? {
        let targetTitle = normalizeMatchToken(title)
        guard !targetTitle.isEmpty else { return nil }

        let rawArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasKnownArtist = !rawArtist.isEmpty && rawArtist != "未知歌手" && rawArtist.lowercased() != "unknown"
        let targetArtist = hasKnownArtist ? normalizeMatchToken(rawArtist) : ""

        var bestSong: NCMSong?
        var bestScore = 0

        for candidate in candidates where candidate.id > 0 {
            let candTitle = normalizeMatchToken(candidate.name)
            guard !candTitle.isEmpty else { continue }

            var score = 0
            if candTitle == targetTitle {
                score += 60
            } else if candTitle.contains(targetTitle) || targetTitle.contains(candTitle) {
                score += 30
            } else {
                continue
            }

            if !targetArtist.isEmpty {
                let candArtist = normalizeMatchToken(candidate.artistsText)
                if candArtist == targetArtist {
                    score += 35
                } else if candArtist.contains(targetArtist) || targetArtist.contains(candArtist) {
                    score += 24
                }
            }

            if durationMs > 0 && candidate.durationMs > 0 {
                let diffSec = abs(durationMs - candidate.durationMs) / 1000
                if diffSec <= 5 {
                    score += 20
                } else if diffSec <= 15 {
                    score += 10
                } else if diffSec > 45 {
                    score -= 25
                }
            }

            if score > bestScore {
                bestScore = score
                bestSong = candidate
            }
        }

        return bestScore >= 35 ? bestSong : nil
    }

    private static func normalizeMatchToken(_ raw: String) -> String {
        raw.lowercased()
            .replacingOccurrences(of: #"[\(\[\{（【][^)\]\}）】]*[\)\]\}）】]"#, with: "", options: .regularExpression)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .joined()
    }

    private static func extractTimedEntries(from raw: String) -> [(time: TimeInterval, text: String)] {
        guard let regex = timestampRegex else { return [] }
        var results: [(time: TimeInterval, text: String)] = []

        for rawLine in raw.components(separatedBy: .newlines) {
            let nsLine = rawLine as NSString
            let matches = regex.matches(in: rawLine, range: NSRange(location: 0, length: nsLine.length))
            guard !matches.isEmpty else { continue }

            let cleanText = stripTags(from: rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanText.isEmpty else { continue }

            for match in matches {
                let minStr = nsLine.substring(with: match.range(at: 1))
                let secStr = nsLine.substring(with: match.range(at: 2))
                guard let mins = Double(minStr), let secs = Double(secStr) else { continue }

                var frac: Double = 0
                if match.range(at: 3).location != NSNotFound {
                    let fracStr = nsLine.substring(with: match.range(at: 3))
                    if let fracVal = Double(fracStr) {
                        let divisor = pow(10.0, Double(fracStr.count))
                        frac = fracVal / divisor
                    }
                }
                let time = mins * 60.0 + secs + frac
                results.append((time, cleanText))
            }
        }

        return results.sorted { $0.time < $1.time }
    }

    private static func merge(
        primary: [(time: TimeInterval, text: String)],
        translations: [(time: TimeInterval, text: String)]
    ) -> [NCMLyricLine] {
        var transCursor = 0
        return primary.enumerated().map { index, entry in
            var matchedTranslation: String?
            while transCursor < translations.count && translations[transCursor].time < entry.time - 0.35 {
                transCursor += 1
            }
            if transCursor < translations.count {
                let candidate = translations[transCursor]
                if abs(candidate.time - entry.time) <= 0.35 {
                    matchedTranslation = candidate.text
                }
            }
            return NCMLyricLine(
                id: index,
                time: entry.time,
                text: entry.text,
                translation: matchedTranslation
            )
        }
    }

    private static func stripTags(from line: String) -> String {
        guard let anyTagRegex else { return line }
        let range = NSRange(location: 0, length: (line as NSString).length)
        return anyTagRegex.stringByReplacingMatches(in: line, range: range, withTemplate: "")
    }
}
