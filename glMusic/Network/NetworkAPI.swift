//
//  NetworkAPI.swift
//  glMusic
//
//  Created by go love on 10/23/26.
//

import Foundation
import NeteaseCloudMusicAPI

// MARK: - NetworkManager Core API Endpoints Extension

extension NetworkManager {

    // MARK: - Search

    func search(keywords: String, limit: Int = 30, offset: Int = 0) async throws -> [APISong] {
        let resp = try await client.cloudsearch(keywords: keywords, type: .single, limit: limit, offset: offset)
        let response: SearchResponse = try decodeResponse(resp)
        return response.result?.songs ?? []
    }

    func hotSearch(forceRefresh: Bool = false) async throws -> [HotSearchItem] {
        let cacheKey = "hot_search"
        if !forceRefresh, let cached: [HotSearchItem] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.searchHotDetail()
        let response: HotSearchResponse = try decodeResponse(resp)
        let res = response.data ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300)
        return res
    }

    // MARK: - Song URL（直连解析 + 智能解灰 + 音频规格提取，破解 VIP 30s/45s 试听限制）

    func songURL(id: Int, level: String = "exhigh") async throws -> String? {
        let (url, _) = try await songURLWithSpec(id: id, level: level)
        return url
    }

    func songURLWithSpec(id: Int, level: String = "exhigh") async throws -> (url: String?, spec: AudioQualitySpec) {
        let qualityLevel: SoundQualityType
        switch level {
        case "standard": qualityLevel = .standard
        case "lossless": qualityLevel = .lossless
        case "hires": qualityLevel = .hires
        default: qualityLevel = .exhigh
        }

        let resp = try await client.songUrlV1(ids: [id], level: qualityLevel)
        var firstData: [String: Any]?
        if let dataList = resp.body["data"] as? [[String: Any]],
           let first = dataList.first {
            firstData = first
        }

        var rawUrlString = firstData?["url"] as? String ?? ""

        // 解析真实音频规格参数
        let defaultBitrate: Int
        if qualityLevel == .hires {
            defaultBitrate = 1411200
        } else if qualityLevel == .lossless {
            defaultBitrate = 850000
        } else {
            defaultBitrate = 320000
        }
        let bitrate = firstData?["br"] as? Int ?? defaultBitrate
        let size = (firstData?["size"] as? Int64) ?? Int64((firstData?["size"] as? Int) ?? 0)
        let rawType = (firstData?["type"] as? String)?.uppercased()
        let actualLevel = (firstData?["level"] as? String) ?? level
        let format = rawType ?? ((actualLevel == "hires" || actualLevel == "lossless") ? "FLAC" : "MP3")

        var sampleRate = 44100
        var bitDepth = 16
        if actualLevel == "hires" || actualLevel == "jymaster" || bitrate >= 1000000 {
            bitDepth = 24
            sampleRate = 96000
        } else if actualLevel == "lossless" || format == "FLAC" {
            bitDepth = 16
            sampleRate = 44100
        } else {
            sampleRate = 44100
            bitDepth = 16
        }

        var spec = AudioQualitySpec(
            level: actualLevel,
            format: format,
            bitrate: bitrate,
            sampleRate: sampleRate,
            bitDepth: bitDepth,
            size: size
        )

        // 检测是否为 VIP 试听片段或无可用链接
        let freeTime = firstData?["freeTimeTrialPrivilege"] as? [String: Any]
        let remainTime = freeTime?["remainTime"] as? Int ?? 0
        let hasTrialInfo = firstData?["freeTrialInfo"] != nil && !(firstData?["freeTrialInfo"] is NSNull)
        let isSnippet = (remainTime > 0) || hasTrialInfo || rawUrlString.isEmpty

        // 智能解灰：如果检测到试听或空链接，使用 GD音乐台等音源匹配全曲完整音频
        if isSnippet && autoUnblockEnabled {
            #if DEBUG
            print("🔓 [glMusic] 检测到 VIP 限制或试听片段 (id: \(id), remainTime: \(remainTime)s)，启动智能换源...")
            #endif
            if let unblocked = await unblockManager.match(id: id, quality: "320"), !unblocked.url.isEmpty {
                #if DEBUG
                print("🎉 [glMusic] 智能换源成功！已匹配全曲 320k 完整音源: \(unblocked.platform)")
                #endif
                rawUrlString = unblocked.url
                spec = AudioQualitySpec(
                    level: "exhigh",
                    format: "MP3",
                    bitrate: 320000,
                    sampleRate: 44100,
                    bitDepth: 16,
                    size: 0
                )
            }
        }

        // 回退机制：若仍为空，尝试标准码率 songUrl
        if rawUrlString.isEmpty {
            if let fallbackResp = try? await client.songUrl(ids: [id], br: 320000),
               let dataList = fallbackResp.body["data"] as? [[String: Any]],
               let first = dataList.first,
               let fallbackUrl = first["url"] as? String, !fallbackUrl.isEmpty {
                rawUrlString = fallbackUrl
                spec = AudioQualitySpec(
                    level: "exhigh",
                    format: "MP3",
                    bitrate: 320000,
                    sampleRate: 44100,
                    bitDepth: 16,
                    size: 0
                )
            }
        }

        return (normalizeAudioURL(rawUrlString), spec)
    }

    /// 灰色歌曲直接获取链接（GD音乐台等音源匹配）
    func songURLMatch(id: Int) async throws -> String? {
        if let unblocked = await unblockManager.match(id: id, quality: "320"), !unblocked.url.isEmpty {
            return normalizeAudioURL(unblocked.url)
        }
        return nil
    }

    /// 将经过验证支持 HTTPS 的音频域名升级为 https://，以符合系统 ATS 安全策略
    private func normalizeAudioURL(_ urlStr: String?) -> String? {
        guard let urlStr = urlStr, !urlStr.isEmpty else { return nil }
        guard let url = URL(string: urlStr), let host = url.host?.lowercased() else { return urlStr }

        // 经测试验证，*.music.126.net 泛域名全系支持有效 TLS 1.3 / DigiCert SSL 证书
        if url.scheme?.lowercased() == "http" && (host.hasSuffix(".music.126.net") || host == "music.126.net") {
            var comp = URLComponents(url: url, resolvingAgainstBaseURL: false)
            comp?.scheme = "https"
            return comp?.string ?? urlStr.replacingOccurrences(of: "http://", with: "https://")
        }
        return urlStr
    }

    func songDetail(ids: [Int]) async throws -> [APISong] {
        guard !ids.isEmpty else { return [] }
        let resp = try await client.songDetail(ids: ids)
        let response: SongDetailResponse = try decodeResponse(resp)
        return response.songs ?? []
    }

    // MARK: - Lyrics

    func lyrics(id: Int) async throws -> LyricResponse {
        let cacheKey = "lyrics_new_\(id)"
        if let cached: LyricResponse = await APICache.shared.get(cacheKey) {
            return cached
        }
        do {
            let resp = try await client.lyricNew(id: id)
            let res: LyricResponse = try decodeResponse(resp)
            await APICache.shared.set(cacheKey, value: res, ttl: 1800) // 歌词缓存30分钟
            return res
        } catch {
            let fallbackResp = try await client.lyric(id: id)
            let fallback: LyricResponse = try decodeResponse(fallbackResp)
            await APICache.shared.set(cacheKey, value: fallback, ttl: 1800)
            return fallback
        }
    }

    // MARK: - Recommendations (带内存缓存)

    func personalizedPlaylists(limit: Int = 10, forceRefresh: Bool = false) async throws -> [APIPlaylist] {
        let cacheKey = "personalized_playlists_\(limit)"
        if !forceRefresh, let cached: [APIPlaylist] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.personalized(limit: limit)
        let response: PersonalizedResponse = try decodeResponse(resp)
        let res = response.result ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300) // 缓存5分钟
        return res
    }

    // MARK: - Official Playlists (歌单广场 - 官方歌单)

    func officialPlaylists(
        cat: String = "精选",
        limit: Int = 60,
        offset: Int = 0,
        forceRefresh: Bool = false
    ) async throws -> [APIPlaylist] {
        if cat == "精选" || cat == "全部" {
            let cacheKey = "official_playlists_\(cat)_\(limit)_\(offset)"
            if !forceRefresh, let cached: [APIPlaylist] = await APICache.shared.get(cacheKey) {
                return cached
            }
            // 网易云官方歌单账号 (UID: 1463586082 为云音乐官方歌单)
            let resp = try await client.userPlaylist(uid: 1463586082, limit: limit, offset: offset)
            let response: UserPlaylistResponse = try decodeResponse(resp)
            var res = response.playlist ?? []
            res = res.filter { $0.id != 0 }
            await APICache.shared.set(cacheKey, value: res, ttl: 300)
            return res
        } else {
            let cacheKey = "official_cat_playlists_\(cat)_\(limit)_\(offset)"
            if !forceRefresh, let cached: [APIPlaylist] = await APICache.shared.get(cacheKey) {
                return cached
            }
            // 分类歌单从 /top/playlist 获取并严格过滤只保留官方歌单
            let resp = try await client.topPlaylist(cat: cat, limit: max(limit, 50), offset: offset)
            let response: TopPlaylistResponse = try decodeResponse(resp)
            let list = response.playlists ?? []
            let res = list.filter { $0.isOfficial }
            await APICache.shared.set(cacheKey, value: res, ttl: 300)
            return res
        }
    }

    func playlistHotTags(forceRefresh: Bool = false) async throws -> [APIPlaylistTag] {
        let cacheKey = "playlist_hot_tags"
        if !forceRefresh, let cached: [APIPlaylistTag] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.playlistHot()
        let response: PlaylistHotTagsResponse = try decodeResponse(resp)
        let res = response.tags ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 600)
        return res
    }

    func personalizedNewSongs(forceRefresh: Bool = false) async throws -> [NewSongWrapper] {
        let cacheKey = "personalized_newsongs"
        if !forceRefresh, let cached: [NewSongWrapper] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.personalizedNewsong(limit: 10)
        let response: PersonalizedNewSongResponse = try decodeResponse(resp)
        let res = response.result ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300) // 缓存5分钟
        return res
    }

    // MARK: - Banner (带内存缓存)

    func banner(forceRefresh: Bool = false) async throws -> [APIBanner] {
        let cacheKey = "banners"
        if !forceRefresh, let cached: [APIBanner] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.banner(type: .pc)
        let response: BannerResponse = try decodeResponse(resp)
        let res = response.banners ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300) // 缓存5分钟
        return res
    }

    // MARK: - Playlist (带内存缓存)

    func playlistDetail(id: Int, forceRefresh: Bool = false) async throws -> APIPlaylist? {
        let cacheKey = "playlist_detail_\(id)"
        if !forceRefresh, let cached: APIPlaylist = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.playlistDetail(id: id)
        let response: PlaylistDetailFullResponse = try decodeResponse(resp)
        if let playlist = response.playlist {
            await APICache.shared.set(cacheKey, value: playlist, ttl: 300)
        }
        return response.playlist
    }

    func playlistTracks(
        id: Int,
        limit: Int = 50,
        offset: Int = 0,
        forceRefresh: Bool = false
    ) async throws -> [APISong] {
        let cacheKey = "playlist_tracks_\(id)_\(limit)_\(offset)"
        if !forceRefresh, let cached: [APISong] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.playlistTrackAll(id: id, limit: limit, offset: offset)
        let response: PlaylistTracksResponse = try decodeResponse(resp)
        let res = response.songs ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300)
        return res
    }
}
