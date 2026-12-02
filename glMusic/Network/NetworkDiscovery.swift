//
//  NetworkDiscovery.swift
//  glMusic
//
//  Created by go love on 10/23/26.
//

import Foundation
import NeteaseCloudMusicAPI

// MARK: - NetworkManager Discovery & Browse Endpoints Extension

extension NetworkManager {

    // MARK: - Artists (带内存缓存)

    func topArtists(limit: Int = 30, forceRefresh: Bool = false) async throws -> [APIArtistDetail] {
        let cacheKey = "top_artists_\(limit)"
        if !forceRefresh, let cached: [APIArtistDetail] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.topArtists(limit: limit)
        let response: TopArtistsResponse = try decodeResponse(resp)
        let res = response.artists ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 600) // 缓存10分钟
        return res
    }

    func artistDetail(id: Int, forceRefresh: Bool = false) async throws -> ArtistDetailResponse {
        let cacheKey = "artist_detail_\(id)"
        if !forceRefresh, let cached: ArtistDetailResponse = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.artists(id: id)
        let res: ArtistDetailResponse = try decodeResponse(resp)
        await APICache.shared.set(cacheKey, value: res, ttl: 600)
        return res
    }

    func artistAlbums(id: Int, limit: Int = 30, forceRefresh: Bool = false) async throws -> [APIAlbumDetail] {
        let cacheKey = "artist_albums_\(id)_\(limit)"
        if !forceRefresh, let cached: [APIAlbumDetail] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.artistAlbum(id: id, limit: limit)
        let response: ArtistAlbumResponse = try decodeResponse(resp)
        let res = response.hotAlbums ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 600)
        return res
    }

    // MARK: - Daily Recommend Songs

    func dailyRecommendSongs(forceRefresh: Bool = false) async throws -> [APISong] {
        let cacheKey = "daily_recommend_songs"
        if !forceRefresh, let cached: [APISong] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.recommendSongs()
        let response: DailySongsResponse = try decodeResponse(resp)
        let res = response.data?.dailySongs ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 600)
        return res
    }

    // MARK: - Personal FM (私人 FM)

    func personalFm() async throws -> [APISong] {
        let resp = try await client.personalFm()
        let response: PersonalFmResponse = try decodeResponse(resp)
        return response.data ?? []
    }

    func fmTrash(id: Int, alg: String = "RT", time: Int = 25) async throws -> Bool {
        let resp = try await client.fmTrash(id: id, alg: alg, time: time)
        let response: BaseAPIResponse = try decodeResponse(resp)
        return (response.code == 200)
    }

    // MARK: - Similar Songs & Infinite Roaming (相似歌曲与心动模式漫游)

    func simiSongs(id: Int, limit: Int = 30) async throws -> [APISong] {
        let cacheKey = "simi_songs_\(id)"
        if let cached: [APISong] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.simiSong(id: id, limit: limit)
        let response: SimiSongResponse = try decodeResponse(resp)
        let res = response.songs ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300)
        return res
    }

    func intelligenceList(id: Int, playlistId: Int, count: Int = 20) async throws -> [APISong] {
        let resp = try await client.playmodeIntelligenceList(id: id, pid: playlistId, sid: id, count: count)
        let response: IntelligenceListResponse = try decodeResponse(resp)
        let res = (response.data ?? []).compactMap(\.resolvedSong)
        return res
    }

    /// 根据给定的种子歌曲和上下文歌单，自动获取高质量相似流歌曲 (去除已在播放列表中的歌曲)
    func fetchInfiniteRoamingSongs(
        seedSong: APISong,
        playlistId: Int? = nil,
        excludeSongIds: Set<Int> = []
    ) async -> [APISong] {
        var results: [APISong] = []

        // 1. 如果有歌单上下文，优先尝试心动模式智能算法
        if let pid = playlistId, pid > 0 {
            if let list = try? await intelligenceList(id: seedSong.id, playlistId: pid), !list.isEmpty {
                results = list
            }
        }

        // 2. 如果无歌单上下文或智能接口未返回，尝试相似歌曲推荐
        if results.isEmpty {
            if let list = try? await simiSongs(id: seedSong.id, limit: 30), !list.isEmpty {
                results = list
            }
        }

        // 3. 兜底保障：若冷门歌曲无相似歌曲，请求每日推荐补充，确保无限流「永不停止」
        if results.isEmpty {
            if let daily = try? await dailyRecommendSongs(), !daily.isEmpty {
                results = daily.shuffled()
            }
        }

        // 过滤已存在歌曲和种子本身
        var seen = excludeSongIds
        seen.insert(seedSong.id)
        var filtered: [APISong] = []
        for songItem in results where !seen.contains(songItem.id) {
            seen.insert(songItem.id)
            filtered.append(songItem)
        }

        return filtered
    }

    // MARK: - Like Song

    func likeSong(id: Int, like: Bool = true) async throws -> Bool {
        let resp = try await client.like(id: id, like: like)
        let response: BaseAPIResponse = try decodeResponse(resp)
        return response.code == 200
    }

    func likeList(uid: Int) async throws -> [Int] {
        let resp = try await client.likelist(uid: uid)
        let response: LikeListResponse = try decodeResponse(resp)
        return response.ids ?? []
    }

    // MARK: - Albums (带内存缓存)

    func newAlbums(limit: Int = 30, forceRefresh: Bool = false) async throws -> [APIAlbumDetail] {
        let cacheKey = "new_albums_\(limit)"
        if !forceRefresh, let cached: [APIAlbumDetail] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.albumNew(area: .zh, limit: limit)
        let response: NewAlbumsResponse = try decodeResponse(resp)
        let res = response.albums ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 600)
        return res
    }

    func albumDetail(id: Int, forceRefresh: Bool = false) async throws -> AlbumDetailResponse {
        let cacheKey = "album_detail_\(id)"
        if !forceRefresh, let cached: AlbumDetailResponse = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.album(id: id)
        let res: AlbumDetailResponse = try decodeResponse(resp)
        await APICache.shared.set(cacheKey, value: res, ttl: 600)
        return res
    }

    // MARK: - Toplist (带内存缓存)

    func toplist(forceRefresh: Bool = false) async throws -> [APIPlaylist] {
        let cacheKey = "toplist"
        if !forceRefresh, let cached: [APIPlaylist] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.toplist()
        let response: ToplistResponse = try decodeResponse(resp)
        let res = response.list ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 600)
        return res
    }

    // MARK: - User Playlists

    func userPlaylists(uid: Int, limit: Int = 50, forceRefresh: Bool = false) async throws -> [APIPlaylist] {
        let cacheKey = "user_playlists_\(uid)_\(limit)"
        if !forceRefresh, let cached: [APIPlaylist] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.userPlaylist(uid: uid, limit: limit)
        let response: UserPlaylistResponse = try decodeResponse(resp)
        let res = response.playlist ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 180)
        return res
    }

    // MARK: - DJ Radio (广播 / 电台 / 播客，带内存缓存)

    func djBanners(forceRefresh: Bool = false) async throws -> [APIDJBanner] {
        let cacheKey = "dj_banners"
        if !forceRefresh, let cached: [APIDJBanner] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.djBanner()
        let response: DJBannerResponse = try decodeResponse(resp)
        let res = response.data ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300)
        return res
    }

    func djRecommend(forceRefresh: Bool = false) async throws -> [APIDJRadio] {
        let cacheKey = "dj_recommend"
        if !forceRefresh, let cached: [APIDJRadio] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.djRecommend()
        let response: DJRecommendResponse = try decodeResponse(resp)
        let res = response.djRadios ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300)
        return res
    }

    func djProgramToplist(limit: Int = 10, forceRefresh: Bool = false) async throws -> [APIDJToplistItem] {
        let cacheKey = "dj_program_toplist_\(limit)"
        if !forceRefresh, let cached: [APIDJToplistItem] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.djProgramToplist(limit: limit)
        let response: DJProgramToplistResponse = try decodeResponse(resp)
        let res = response.toplist ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300)
        return res
    }

    func djCategories(forceRefresh: Bool = false) async throws -> [APIDJCategory] {
        let cacheKey = "dj_categories"
        if !forceRefresh, let cached: [APIDJCategory] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.djCatelist()
        let response: DJCategoryResponse = try decodeResponse(resp)
        let res = response.categories ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 1800)
        return res
    }

    func djRadiosByCategory(typeId: Int, forceRefresh: Bool = false) async throws -> [APIDJRadio] {
        let cacheKey = "dj_radios_category_\(typeId)"
        if !forceRefresh, let cached: [APIDJRadio] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.djRecommendType(cateId: typeId)
        let response: DJRecommendResponse = try decodeResponse(resp)
        let res = response.djRadios ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300)
        return res
    }

    func djRadioDetail(rid: Int, forceRefresh: Bool = false) async throws -> APIDJRadio? {
        let cacheKey = "dj_radio_detail_\(rid)"
        if !forceRefresh, let cached: APIDJRadio = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.djDetail(rid: rid)
        let response: DJDetailResponse = try decodeResponse(resp)
        if let radioData = response.data {
            await APICache.shared.set(cacheKey, value: radioData, ttl: 300)
        }
        return response.data
    }

    func djRadioPrograms(
        rid: Int,
        limit: Int = 50,
        offset: Int = 0,
        forceRefresh: Bool = false
    ) async throws -> [APIDJProgram] {
        let cacheKey = "dj_programs_\(rid)_\(limit)_\(offset)"
        if !forceRefresh, let cached: [APIDJProgram] = await APICache.shared.get(cacheKey) {
            return cached
        }
        let resp = try await client.djProgram(rid: rid, limit: limit, offset: offset)
        let response: DJProgramResponse = try decodeResponse(resp)
        let res = response.programs ?? []
        await APICache.shared.set(cacheKey, value: res, ttl: 300)
        return res
    }

    func djProgramDetail(id: Int) async throws -> APIDJProgram? {
        let resp = try await client.djProgramDetail(id: id)
        let response: DJProgramDetailResponse = try decodeResponse(resp)
        return response.program
    }
}
