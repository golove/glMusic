//
//  PrivateLibraryManager.swift
//  glMusic
//
//  Created by go love on 12/28/26.
//

import Foundation
import os

// MARK: - Playback Bridge Metadata

nonisolated struct PrivateTrackPlaybackMeta: Sendable {
    let songId: Int
    let serverId: UUID
    let serverName: String
    let trackId: String
    let title: String
    let artist: String
    let bitRateKbps: Int?
    let suffix: String?
    let sizeBytes: Int64?
    let client: SubsonicClient
}

// MARK: - Private Library Manager

@MainActor
@Observable
final class PrivateLibraryManager {
    static let shared = PrivateLibraryManager()

    var servers: [PrivateLibraryServerConfig] {
        didSet {
            guard !isApplyingLoadedState else { return }
            persistServers()
        }
    }

    var activeServerId: UUID? {
        didSet {
            guard !isApplyingLoadedState else { return }
            if oldValue != activeServerId {
                cachedClient = nil
            }
            if let activeServerId {
                defaults.set(activeServerId.uuidString, forKey: Self.activeServerDefaultsKey)
            } else {
                defaults.removeObject(forKey: Self.activeServerDefaultsKey)
            }
        }
    }

    var activeServer: PrivateLibraryServerConfig? {
        if let activeServerId, let match = servers.first(where: { $0.id == activeServerId }) {
            return match
        }
        return servers.first
    }

    var isLoading = false
    var connectionError: String?
    var serverInfo: SubsonicServerInfo?

    var albumListType: SubsonicAlbumListType = .newest
    var albums: [PrivateAlbum] = []
    var artists: [PrivateArtist] = []
    var playlists: [PrivatePlaylist] = []

    @ObservationIgnored private let storageFileURL: URL
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isApplyingLoadedState = false
    @ObservationIgnored private var cachedClient: (serverId: UUID, client: SubsonicClient)?

    /// 线程安全的私有曲库播放元数据注册表（支持后台 LyricsService 与 PlayerManager 读取）
    @ObservationIgnored nonisolated private let playbackRegistry = OSAllocatedUnfairLock<[Int: PrivateTrackPlaybackMeta]>(initialState: [:])

    nonisolated static let activeServerDefaultsKey = "private_library_active_server_id"
    /// 私有曲库负 ID 命名空间：避开网易云正 ID 及本地导入歌曲负 ID
    nonisolated static let songIdNamespaceBase: Int = -2_000_000_000

    private convenience init() {
        self.init(
            storageFileURL: AppPaths.appSupportFile("private_library_servers.json"),
            defaults: .standard
        )
    }

    init(storageFileURL: URL, defaults: UserDefaults = .standard) {
        self.storageFileURL = storageFileURL
        self.defaults = defaults
        self.isApplyingLoadedState = true
        self.servers = Self.loadServersSync(from: storageFileURL)
        if let savedId = defaults.string(forKey: Self.activeServerDefaultsKey),
           let uuid = UUID(uuidString: savedId),
           self.servers.contains(where: { $0.id == uuid }) {
            self.activeServerId = uuid
        } else {
            self.activeServerId = self.servers.first?.id
        }
        self.isApplyingLoadedState = false
    }

    // MARK: - Persistence

    @ObservationIgnored nonisolated static let persistenceQueue = DispatchQueue(label: "com.glmusic.privateLibrary.persistence", qos: .utility)

    nonisolated static func loadServersSync(from fileURL: URL) -> [PrivateLibraryServerConfig] {
        if AppPaths.isRunningTests {
            persistenceQueue.sync {}
        }
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([PrivateLibraryServerConfig].self, from: data) else {
            return []
        }
        return decoded
    }

    private func persistServers() {
        let snapshot = servers
        let targetURL = storageFileURL
        Self.persistenceQueue.async {
            do {
                let data = try JSONEncoder().encode(snapshot)
                try FileManager.default.createDirectory(
                    at: targetURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try data.write(to: targetURL, options: .atomic)
            } catch {
                AppLogger.storage.error("保存私有曲库服务器配置失败: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - Server CRUD & Auth

    func makeClient(for server: PrivateLibraryServerConfig, passwordOverride: String? = nil) -> SubsonicClient? {
        let password = passwordOverride ?? KeychainHelper.loadSecret(account: server.keychainAccount)
        guard let password, !password.isEmpty else { return nil }
        return SubsonicClient(baseURL: server.baseURL, username: server.username, password: password)
    }

    func activeClient() -> SubsonicClient? {
        guard let server = activeServer else {
            cachedClient = nil
            return nil
        }
        if let cached = cachedClient, cached.serverId == server.id {
            return cached.client
        }
        guard let client = makeClient(for: server) else {
            cachedClient = nil
            return nil
        }
        cachedClient = (serverId: server.id, client: client)
        return client
    }

    func testConnection(baseURL: String, username: String, password: String) async throws -> SubsonicServerInfo {
        let validURL = try Self.normalizedServerURL(baseURL)
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUser.isEmpty, !password.isEmpty else {
            throw PrivateLibraryError.missingCredentials
        }
        let client = SubsonicClient(baseURL: validURL, username: cleanUser, password: password)
        return try await client.ping()
    }

    @discardableResult
    func saveServer(
        id: UUID? = nil,
        name: String,
        baseURL: String,
        username: String,
        password: String
    ) throws -> PrivateLibraryServerConfig {
        let validURL = try Self.normalizedServerURL(baseURL)
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUser.isEmpty else { throw PrivateLibraryError.missingCredentials }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmedName.isEmpty ? (URL(string: validURL)?.host ?? "Navidrome") : trimmedName

        if let id, let idx = servers.firstIndex(where: { $0.id == id }) {
            servers[idx].name = resolvedName
            servers[idx].baseURL = validURL
            servers[idx].username = cleanUser
            if !password.isEmpty {
                KeychainHelper.saveSecret(password, account: servers[idx].keychainAccount)
            }
            cachedClient = nil
            activeServerId = servers[idx].id
            return servers[idx]
        } else {
            guard !password.isEmpty else { throw PrivateLibraryError.missingCredentials }
            let config = PrivateLibraryServerConfig(
                id: id ?? UUID(),
                name: resolvedName,
                baseURL: validURL,
                username: cleanUser
            )
            KeychainHelper.saveSecret(password, account: config.keychainAccount)
            cachedClient = nil
            servers.append(config)
            activeServerId = config.id
            return config
        }
    }

    func removeServer(id: UUID) {
        if let target = servers.first(where: { $0.id == id }) {
            KeychainHelper.deleteSecret(account: target.keychainAccount)
        }
        if cachedClient?.serverId == id {
            cachedClient = nil
        }
        servers.removeAll { $0.id == id }
        if activeServerId == id {
            activeServerId = servers.first?.id
        }
        if servers.isEmpty {
            albums = []
            artists = []
            playlists = []
            serverInfo = nil
            connectionError = nil
        }
    }

    nonisolated static func normalizedServerURL(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            throw PrivateLibraryError.invalidServerURL
        }
        return trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
    }

    // MARK: - Data Loading

    func refreshActiveLibrary() async {
        guard let client = activeClient() else {
            connectionError = nil
            return
        }
        isLoading = true
        connectionError = nil
        defer { isLoading = false }

        do {
            let info = try await client.ping()
            serverInfo = info
            async let fetchedAlbums = client.fetchAlbums(type: albumListType, size: 60, offset: 0)
            async let fetchedArtists = client.fetchArtists()
            async let fetchedPlaylists = client.fetchPlaylists()
            let (a, ar, p) = try await (fetchedAlbums, fetchedArtists, fetchedPlaylists)
            albums = a
            artists = ar
            playlists = p
        } catch {
            connectionError = error.localizedDescription
        }
    }

    func reloadAlbums(type: SubsonicAlbumListType) async {
        albumListType = type
        guard let client = activeClient() else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            albums = try await client.fetchAlbums(type: type, size: 60, offset: 0)
            connectionError = nil
        } catch {
            connectionError = error.localizedDescription
        }
    }

    // MARK: - Playback & Lyrics Bridge

    /// 为私有曲库单曲生成确定性负 ID（位于 -2_000_000_000 以下，避免与网易云正 ID 及本地导入歌曲冲突）
    nonisolated static func deterministicSongId(serverId: UUID, trackId: String) -> Int {
        let combined = "\(serverId.uuidString):\(trackId)"
        var hash: UInt64 = 14695981039346656037 // FNV-1a 64-bit
        for byte in combined.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        let offset = Int(hash % 1_000_000_000) + 1
        return songIdNamespaceBase - offset
    }

    func makeAPISong(from track: PrivateTrack, server: PrivateLibraryServerConfig, client: SubsonicClient) -> APISong {
        let songId = Self.deterministicSongId(serverId: server.id, trackId: track.id)
        let meta = PrivateTrackPlaybackMeta(
            songId: songId,
            serverId: server.id,
            serverName: server.name,
            trackId: track.id,
            title: track.title,
            artist: track.artist,
            bitRateKbps: track.bitRateKbps,
            suffix: track.suffix,
            sizeBytes: track.sizeBytes,
            client: client
        )
        playbackRegistry.withLock { $0[songId] = meta }

        let coverString = track.coverArtId.flatMap { client.coverArtURL(for: $0, size: 400)?.absoluteString }
        var song = APISong(
            id: songId,
            name: track.title,
            artists: [APIArtistBrief(id: nil, name: track.artist, picUrl: nil)],
            album: APIAlbumBrief(id: nil, name: track.album, picUrl: coverString),
            duration: track.durationSec * 1000
        )
        if let suffix = track.suffix?.lowercased(), ["flac", "alac", "wav", "aiff"].contains(suffix) {
            song.losslessTier = APIQualityTier(br: (track.bitRateKbps ?? 900) * 1000)
        } else if let br = track.bitRateKbps, br >= 320 {
            song.highTier = APIQualityTier(br: br * 1000)
        }
        return song
    }

    nonisolated func trackMetadata(for songId: Int) -> PrivateTrackPlaybackMeta? {
        playbackRegistry.withLock { $0[songId] }
    }

    nonisolated func resolvePlaybackSource(for songId: Int, quality: String) -> (url: URL, spec: AudioQualitySpec)? {
        guard let meta = playbackRegistry.withLock({ $0[songId] }) else { return nil }
        // 若用户选择了标准/极高，可按需透传 maxBitRate；无损/Hi-Res 则直出原文件
        let maxBitRate: Int? = switch quality {
        case "standard": 128
        case "exhigh": 320
        default: nil
        }
        guard let streamURL = meta.client.streamURL(for: meta.trackId, maxBitRateKbps: maxBitRate) else {
            return nil
        }
        let format = (meta.suffix ?? "AUDIO").uppercased()
        let isLossless = ["FLAC", "ALAC", "WAV", "AIFF"].contains(format) && maxBitRate == nil
        let effectiveBitrate = (maxBitRate ?? meta.bitRateKbps ?? (isLossless ? 900 : 320)) * 1000
        let spec = AudioQualitySpec(
            level: isLossless ? "lossless" : (effectiveBitrate <= 128_000 ? "standard" : "exhigh"),
            format: maxBitRate != nil ? "MP3" : format,
            bitrate: effectiveBitrate,
            sampleRate: 44_100,
            bitDepth: 16,
            size: meta.sizeBytes ?? 0,
            isTrial: false,
            sourceName: meta.serverName
        )
        return (streamURL, spec)
    }

    /// 优先从私有曲库服务器拉取歌词，若服务器无歌词且允许在线回退则自动用「歌名 歌手」在网易云匹配逐字/滚动歌词
    nonisolated func fetchLyrics(for songId: Int, allowOnlineFallback: Bool = true) async -> [LyricLine]? {
        guard let meta = playbackRegistry.withLock({ $0[songId] }) else { return nil }

        // 1. 尝试 Subsonic getLyrics.view
        if let rawLyrics = try? await meta.client.fetchLyrics(artist: meta.artist, title: meta.title),
           !rawLyrics.isEmpty {
            let parsed = LyricsService.shared.parseLRC(lrc: rawLyrics, translation: nil)
            if !parsed.isEmpty {
                return parsed
            }
            // 纯文本无时间戳歌词：逐行展示
            let plainLines = rawLyrics
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .enumerated()
                .map { idx, line in LyricLine(time: Double(idx) * 3.0, text: line) }
            if !plainLines.isEmpty { return plainLines }
        }

        // 2. 自动按歌名+歌手在网易云匹配同步歌词（YRC / LRC）
        guard allowOnlineFallback else { return nil }
        let keyword = "\(meta.title) \(meta.artist)".trimmingCharacters(in: .whitespaces)
        if !keyword.isEmpty,
           let matched = try? await NetworkManager.shared.search(keywords: keyword, limit: 3).first,
           let resp = try? await NetworkManager.shared.lyrics(id: matched.id) {
            let lines = LyricsService.shared.parseLyrics(
                yrc: resp.yrc?.lyric,
                lrc: resp.lrc?.lyric,
                translation: resp.tlyric?.lyric
            )
            if !lines.isEmpty { return lines }
        }

        return nil
    }
}
