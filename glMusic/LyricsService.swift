//
//  LyricsService.swift
//  glMusic
//
//  Created by go love on 11/10/26.
//

import Foundation
import os

/// 独立歌词解析、异步多源逐字匹配与双语/罗马音服务（全链路 nonisolated，零主线程正则/磁盘阻塞）
nonisolated final class LyricsService: Sendable {
    static let shared = LyricsService()

    static let maxCachedSongs = 64

    private struct CacheState: Sendable {
        var payloads: [Int: ResolvedLyricsPayload] = [:]
        var order: [Int] = []
    }

    private let cache = OSAllocatedUnfairLock<CacheState>(initialState: CacheState())

    private init() {}

    // MARK: - Public Fetch APIs

    /// 兼容旧签名：仅返回解析后的歌词行
    func fetchLyrics(for songId: Int) async -> [LyricLine] {
        let context = LyricTrackContext(songId: songId, title: "", artist: "", durationMs: 0)
        return await fetchLyrics(for: context).lines
    }

    /// 播放侧统一入口：带内存缓存的多源逐字匹配（优先本地离线 YRC，其次网易云/酷狗逐字，最后回退 LRC）
    func fetchLyrics(for context: LyricTrackContext, forceRefresh: Bool = false) async -> ResolvedLyricsPayload {
        if !forceRefresh {
            if let hit = cachedPayload(for: context.songId) {
                if hit.source == .none {
                    let placeholderKey = context.songId < 0 ? "暂无本地歌词" : "暂无歌词"
                    let text = await MainActor.run { placeholderKey.localized }
                    return ResolvedLyricsPayload(
                        yrc: nil,
                        lrc: nil,
                        translation: nil,
                        romanization: nil,
                        source: .none,
                        lines: [LyricLine(time: 0, text: text)]
                    )
                }
                return hit
            }
        } else {
            removeCachedPayload(for: context.songId)
        }

        let payload = await resolveLyricsPayload(
            for: context,
            preferOnlineWordUpgrade: true,
            forceRefresh: forceRefresh
        )

        if payload.source != .none && !payload.lines.isEmpty {
            storeCachedPayload(payload, for: context.songId)
            return payload
        }

        // 缓存未命中/纯音乐负结果，避免重播或预加载时重复触发 6 次网络瀑布
        storeCachedPayload(
            ResolvedLyricsPayload(
                yrc: nil,
                lrc: nil,
                translation: nil,
                romanization: nil,
                source: .none,
                lines: []
            ),
            for: context.songId
        )

        let placeholderKey = context.songId < 0 ? "暂无本地歌词" : "暂无歌词"
        let text = await MainActor.run { placeholderKey.localized }
        return ResolvedLyricsPayload(
            yrc: nil,
            lrc: nil,
            translation: nil,
            romanization: nil,
            source: .none,
            lines: [LyricLine(time: 0, text: text)]
        )
    }

    /// 播放与下载共用的核心多源逐字歌词匹配引擎
    func resolveLyricsPayload(
        for context: LyricTrackContext,
        preferOnlineWordUpgrade: Bool = true,
        forceRefresh: Bool = false
    ) async -> ResolvedLyricsPayload {
        let resolvedContext = await enrichedContextIfNeeded(context)

        // 1. 优先读取本地离线/伴生歌词
        let localFiles = DownloadManager.shared.localLyricFileURLsOffMain(for: resolvedContext.songId)
        var localFallback: ResolvedLyricsPayload?
        if !forceRefresh {
            let localTrans = localFiles.translationURL.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            let localRoma = localFiles.romanizationURL.flatMap { try? String(contentsOf: $0, encoding: .utf8) }

            if let yrcURL = localFiles.yrcURL,
               let yrcText = try? String(contentsOf: yrcURL, encoding: .utf8),
               !yrcText.isEmpty {
                let parsed = parseYRC(yrc: yrcText, translation: localTrans, romanization: localRoma)
                if !parsed.isEmpty {
                    return ResolvedLyricsPayload(
                        yrc: yrcText,
                        lrc: nil,
                        translation: localTrans,
                        romanization: localRoma,
                        source: .localYRC,
                        lines: parsed
                    )
                }
            }

            if let lrcURL = localFiles.lrcURL,
               let rawData = try? Data(contentsOf: lrcURL),
               !rawData.isEmpty {
                if let krcText = decryptKRC(rawData) {
                    let krcParsed = parseKRCWithMetadata(krc: krcText, translation: localTrans, romanization: localRoma)
                    if !krcParsed.lines.isEmpty {
                        let yrcSerialized = serializeToYRC(krcParsed.lines)
                        let finalTrans = localTrans ?? krcParsed.embeddedTranslation
                        let finalRoma = localRoma ?? krcParsed.embeddedRomanization
                        return ResolvedLyricsPayload(
                            yrc: yrcSerialized,
                            lrc: nil,
                            translation: finalTrans,
                            romanization: finalRoma,
                            source: .localYRC,
                            lines: krcParsed.lines
                        )
                    }
                } else if let localText = decodeLyricData(rawData), !localText.isEmpty {
                    if looksLikeYRC(localText) {
                        let parsed = parseYRC(yrc: localText, translation: localTrans, romanization: localRoma)
                        if !parsed.isEmpty {
                            return ResolvedLyricsPayload(
                                yrc: localText,
                                lrc: nil,
                                translation: localTrans,
                                romanization: localRoma,
                                source: .localYRC,
                                lines: parsed
                            )
                        }
                    } else if looksLikeKRC(localText) {
                        let krcParsed = parseKRCWithMetadata(krc: localText, translation: localTrans, romanization: localRoma)
                        if !krcParsed.lines.isEmpty {
                            return ResolvedLyricsPayload(
                                yrc: serializeToYRC(krcParsed.lines),
                                lrc: nil,
                                translation: localTrans ?? krcParsed.embeddedTranslation,
                                romanization: localRoma ?? krcParsed.embeddedRomanization,
                                source: .localYRC,
                                lines: krcParsed.lines
                            )
                        }
                    } else {
                        let parsed = parseLRC(lrc: localText, translation: localTrans, romanization: localRoma)
                        if !parsed.isEmpty {
                            let isWord = parsed.contains(where: \.isWordSynced)
                            localFallback = ResolvedLyricsPayload(
                                yrc: isWord ? serializeToYRC(parsed) : nil,
                                lrc: localText,
                                translation: localTrans,
                                romanization: localRoma,
                                source: isWord ? .enhancedLRC : .localLRC,
                                lines: parsed
                            )
                            if isWord || !preferOnlineWordUpgrade {
                                return localFallback!
                            }
                        }
                    }
                }
            }
        }

        // 2. 网易云主接口 lyricNew(id:)
        var neteaseFallbackLRC: ResolvedLyricsPayload?
        var primaryTrans: String?
        var primaryRoma: String?
        var primaryYrcTrans: String?
        var primaryYrcRoma: String?

        if resolvedContext.songId > 0 {
            if let resp = try? await NetworkManager.shared.lyrics(id: resolvedContext.songId) {
                primaryTrans = nonEmpty(resp.tlyric?.lyric)
                primaryRoma = nonEmpty(resp.romalrc?.lyric)
                primaryYrcTrans = nonEmpty(resp.ytlrc?.lyric)
                primaryYrcRoma = nonEmpty(resp.yromalrc?.lyric)

                if let yrc = nonEmpty(resp.yrc?.lyric) {
                    let trans = primaryYrcTrans ?? primaryTrans
                    let roma = primaryYrcRoma ?? primaryRoma
                    let lines = parseYRC(yrc: yrc, translation: trans, romanization: roma)
                    if !lines.isEmpty {
                        persistUpgradedIfDownloaded(songId: resolvedContext.songId, yrc: yrc, trans: trans, roma: roma, isLocalFallbackPresent: localFallback != nil)
                        return ResolvedLyricsPayload(
                            yrc: yrc,
                            lrc: nonEmpty(resp.lrc?.lyric),
                            translation: trans,
                            romanization: roma,
                            source: .neteaseYRC,
                            lines: lines
                        )
                    }
                }

                if let klyric = nonEmpty(resp.klyric?.lyric) {
                    let trans = primaryYrcTrans ?? primaryTrans
                    let roma = primaryYrcRoma ?? primaryRoma
                    let lines = parseKLyric(klyric: klyric, translation: trans, romanization: roma)
                    if !lines.isEmpty {
                        let serialized = serializeToYRC(lines)
                        persistUpgradedIfDownloaded(songId: resolvedContext.songId, yrc: serialized, trans: trans, roma: roma, isLocalFallbackPresent: localFallback != nil)
                        return ResolvedLyricsPayload(
                            yrc: serialized,
                            lrc: nonEmpty(resp.lrc?.lyric),
                            translation: trans,
                            romanization: roma,
                            source: .neteaseKLyric,
                            lines: lines
                        )
                    }
                }

                if let lrc = nonEmpty(resp.lrc?.lyric) {
                    let lines = parseLRC(lrc: lrc, translation: primaryTrans, romanization: primaryRoma)
                    if !lines.isEmpty {
                        let isEnhanced = lines.contains(where: \.isWordSynced)
                        if isEnhanced {
                            let serialized = serializeToYRC(lines)
                            persistUpgradedIfDownloaded(songId: resolvedContext.songId, yrc: serialized, trans: primaryTrans, roma: primaryRoma, isLocalFallbackPresent: localFallback != nil)
                            return ResolvedLyricsPayload(
                                yrc: serialized,
                                lrc: lrc,
                                translation: primaryTrans,
                                romanization: primaryRoma,
                                source: .enhancedLRC,
                                lines: lines
                            )
                        }
                        neteaseFallbackLRC = ResolvedLyricsPayload(
                            yrc: nil,
                            lrc: lrc,
                            translation: primaryTrans,
                            romanization: primaryRoma,
                            source: .neteaseLRC,
                            lines: lines
                        )
                    }
                }
            }
        }

        let referenceLines = neteaseFallbackLRC?.lines ?? localFallback?.lines
        let baseTrans = primaryYrcTrans ?? primaryTrans ?? localFallback?.translation
        let baseRoma = primaryYrcRoma ?? primaryRoma ?? localFallback?.romanization
        let baseLRC = neteaseFallbackLRC?.lrc ?? localFallback?.lrc

        // 3. 网易云同曲跨 ID 逐字搜索
        if preferOnlineWordUpgrade,
           !resolvedContext.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let matchedNetease = await searchNeteaseWordLyrics(
               context: resolvedContext,
               referenceLines: referenceLines,
               baseTrans: baseTrans,
               baseRoma: baseRoma,
               baseLRC: baseLRC
           ) {
            if let yrc = matchedNetease.yrc {
                persistUpgradedIfDownloaded(
                    songId: resolvedContext.songId,
                    yrc: yrc,
                    trans: matchedNetease.translation,
                    roma: matchedNetease.romanization,
                    isLocalFallbackPresent: localFallback != nil
                )
            }
            return matchedNetease
        }

        // 4. 酷狗 KRC 逐字兜底
        if preferOnlineWordUpgrade,
           !resolvedContext.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let kugou = await KugouLyricsProvider.fetchWordLyrics(
               context: resolvedContext,
               referenceLines: referenceLines
           ) {
            let finalTrans = baseTrans ?? kugou.embeddedTranslation
            let finalRoma = baseRoma ?? kugou.embeddedRomanization
            var lines = kugou.lines
            if let baseTrans, !baseTrans.isEmpty {
                attachTranslation(to: &lines, translation: baseTrans)
            }
            if let baseRoma, !baseRoma.isEmpty {
                attachRomanization(to: &lines, romanization: baseRoma)
            }
            let serialized = serializeToYRC(lines)
            persistUpgradedIfDownloaded(
                songId: resolvedContext.songId,
                yrc: serialized,
                trans: finalTrans,
                roma: finalRoma,
                isLocalFallbackPresent: localFallback != nil
            )
            return ResolvedLyricsPayload(
                yrc: serialized,
                lrc: baseLRC,
                translation: finalTrans,
                romanization: finalRoma,
                source: .kugouKRC,
                lines: lines
            )
        }

        // 5. 私有曲库与最终回退
        if resolvedContext.songId < 0,
           let privateLines = await PrivateLibraryManager.shared.fetchLyrics(for: resolvedContext.songId, allowOnlineFallback: false),
           !privateLines.isEmpty {
            let isWord = privateLines.contains(where: \.isWordSynced)
            return ResolvedLyricsPayload(
                yrc: isWord ? serializeToYRC(privateLines) : nil,
                lrc: nil,
                translation: nil,
                romanization: nil,
                source: isWord ? .neteaseYRC : .privateServer,
                lines: privateLines
            )
        }

        if let neteaseFallbackLRC { return neteaseFallbackLRC }
        if let localFallback { return localFallback }
        return .empty
    }

    /// 跨 ID 搜索网易云同曲逐字歌词（严格通过版本/时长/歌词重叠率校验）
    private func searchNeteaseWordLyrics(
        context: LyricTrackContext,
        referenceLines: [LyricLine]?,
        baseTrans: String?,
        baseRoma: String?,
        baseLRC: String?
    ) async -> ResolvedLyricsPayload? {
        let keyword = "\(context.title) \(context.artist)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty,
              let songs = try? await NetworkManager.shared.search(keywords: keyword, limit: 6),
              !songs.isEmpty,
              !Task.isCancelled else {
            return nil
        }

        let candidates = songs.compactMap { song -> (song: APISong, score: Double)? in
            guard song.id != context.songId else { return nil }
            let score = LyricsMatchScorer.scoreCandidate(
                targetTitle: context.title,
                targetArtist: context.artist,
                targetDurationMs: context.durationMs,
                candidateTitle: song.name,
                candidateArtist: song.displayArtist,
                candidateDurationMs: song.durationMs
            )
            guard score >= LyricsMatchScorer.minimumAcceptScore else { return nil }
            return (song, score)
        }
        .sorted { $0.score > $1.score }
        .prefix(3)

        guard !candidates.isEmpty else { return nil }

        let responses: [(APISong, LyricResponse)] = await withTaskGroup(of: (APISong, LyricResponse)?.self) { group in
            for entry in candidates {
                group.addTask {
                    guard !Task.isCancelled,
                          let resp = try? await NetworkManager.shared.lyrics(id: entry.song.id) else {
                        return nil
                    }
                    return (entry.song, resp)
                }
            }
            var collected: [(APISong, LyricResponse)] = []
            for await item in group {
                if let item { collected.append(item) }
            }
            return collected
        }

        let scoreOrder = Dictionary(uniqueKeysWithValues: candidates.map { ($0.song.id, $0.score) })
        let sortedResponses = responses.sorted {
            (scoreOrder[$0.0.id] ?? 0) > (scoreOrder[$1.0.id] ?? 0)
        }

        for (_, resp) in sortedResponses {
            let trans = baseTrans ?? nonEmpty(resp.ytlrc?.lyric) ?? nonEmpty(resp.tlyric?.lyric)
            let roma = baseRoma ?? nonEmpty(resp.yromalrc?.lyric) ?? nonEmpty(resp.romalrc?.lyric)

            if let yrc = nonEmpty(resp.yrc?.lyric) {
                let lines = parseYRC(yrc: yrc, translation: trans, romanization: roma)
                guard !lines.isEmpty, lines.contains(where: \.isWordSynced) else { continue }
                if let ref = referenceLines, !ref.isEmpty {
                    let overlap = LyricsMatchScorer.lyricTextOverlapRatio(reference: ref, candidate: lines)
                    if overlap < LyricsMatchScorer.minimumOverlapRatio { continue }
                }
                return ResolvedLyricsPayload(
                    yrc: yrc,
                    lrc: baseLRC ?? nonEmpty(resp.lrc?.lyric),
                    translation: trans,
                    romanization: roma,
                    source: .neteaseYRC,
                    lines: lines
                )
            }

            if let klyric = nonEmpty(resp.klyric?.lyric) {
                let lines = parseKLyric(klyric: klyric, translation: trans, romanization: roma)
                guard !lines.isEmpty, lines.contains(where: \.isWordSynced) else { continue }
                if let ref = referenceLines, !ref.isEmpty {
                    let overlap = LyricsMatchScorer.lyricTextOverlapRatio(reference: ref, candidate: lines)
                    if overlap < LyricsMatchScorer.minimumOverlapRatio { continue }
                }
                return ResolvedLyricsPayload(
                    yrc: serializeToYRC(lines),
                    lrc: baseLRC ?? nonEmpty(resp.lrc?.lyric),
                    translation: trans,
                    romanization: roma,
                    source: .neteaseKLyric,
                    lines: lines
                )
            }
        }
        return nil
    }

    private func enrichedContextIfNeeded(_ context: LyricTrackContext) async -> LyricTrackContext {
        if !context.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return context
        }
        if context.songId < 0, let meta = PrivateLibraryManager.shared.trackMetadata(for: context.songId) {
            return LyricTrackContext(
                songId: context.songId,
                title: meta.title,
                artist: meta.artist,
                durationMs: context.durationMs
            )
        }
        if let local = await MainActor.run(body: { DownloadManager.shared.downloadedSongsById[context.songId] }) {
            return LyricTrackContext(
                songId: context.songId,
                title: local.name,
                artist: local.artist,
                durationMs: local.durationMs
            )
        }
        return context
    }

    private func persistUpgradedIfDownloaded(
        songId: Int,
        yrc: String,
        trans: String?,
        roma: String?,
        isLocalFallbackPresent: Bool
    ) {
        guard isLocalFallbackPresent else { return }
        DownloadManager.shared.saveUpgradedWordLyrics(
            songId: songId,
            yrc: yrc,
            translation: trans,
            romanization: roma
        )
    }

    // MARK: - Memory Cache

    func cachedPayload(for songId: Int) -> ResolvedLyricsPayload? {
        cache.withLock { state in
            guard let payload = state.payloads[songId] else { return nil }
            if let idx = state.order.firstIndex(of: songId), idx != state.order.count - 1 {
                state.order.remove(at: idx)
                state.order.append(songId)
            }
            return payload
        }
    }

    func storeCachedPayload(_ payload: ResolvedLyricsPayload, for songId: Int) {
        cache.withLock { state in
            if let idx = state.order.firstIndex(of: songId) {
                state.order.remove(at: idx)
            }
            state.order.append(songId)
            state.payloads[songId] = payload
            while state.order.count > Self.maxCachedSongs {
                let evicted = state.order.removeFirst()
                state.payloads.removeValue(forKey: evicted)
            }
        }
    }

    func removeCachedPayload(for songId: Int) {
        cache.withLock { state in
            state.payloads.removeValue(forKey: songId)
            state.order.removeAll { $0 == songId }
        }
    }

    // MARK: - Playback Index Lookup

    /// 根据播放时间定位当前歌词行索引（O(1) 局部命中 + O(log n) 二分查找）
    func findLyricIndex(at time: TimeInterval, in lyrics: [LyricLine], currentIndex: Int) -> Int {
        let count = lyrics.count
        guard count > 0 else { return 0 }
        let curr = currentIndex

        if curr >= 0 && curr < count && lyrics[curr].time <= time
            && (curr + 1 >= count || lyrics[curr + 1].time > time) {
            return curr
        }

        if curr + 1 < count && lyrics[curr + 1].time <= time
            && (curr + 2 >= count || lyrics[curr + 2].time > time) {
            return curr + 1
        }

        if time < lyrics[0].time { return 0 }
        var lo = 0
        var hi = count - 1
        while lo < hi {
            let mid = (lo + hi + 1) >> 1
            if lyrics[mid].time <= time {
                lo = mid
            } else {
                hi = mid - 1
            }
        }
        return lo
    }

    static let gbkEncoding = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        )
    )

    func decodeLyricData(_ data: Data) -> String? {
        for encoding in [String.Encoding.utf8, .unicode, Self.gbkEncoding] {
            if let text = String(data: data, encoding: encoding), !text.isEmpty {
                return text
            }
        }
        return nil
    }

    @inline(__always)
    func nonEmpty(_ s: String?) -> String? {
        guard let s, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return s
    }

    @inline(__always)
    static func decodeUTF8(_ bytes: UnsafeBufferPointer<UInt8>, start: Int, end: Int) -> String {
        guard start < end else { return "" }
        return String(decoding: UnsafeBufferPointer(rebasing: bytes[start..<end]), as: UTF8.self)
    }

    @inline(__always)
    static func isBlank(_ s: String) -> Bool {
        s.utf8.allSatisfy { $0 == 0x20 || $0 == 0x09 }
    }

    @inline(__always)
    static func trimWhitespace(_ s: String) -> String {
        if let first = s.utf8.first, first != 0x20 && first != 0x09,
           let last = s.utf8.last, last != 0x20 && last != 0x09 {
            return s
        }
        return s.trimmingCharacters(in: .whitespaces)
    }
}
