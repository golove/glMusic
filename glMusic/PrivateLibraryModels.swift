//
//  PrivateLibraryModels.swift
//  glMusic
//
//  Created by go love on 12/28/26.
//

import Foundation

// MARK: - Server Configuration & Errors

nonisolated struct PrivateLibraryServerConfig: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    var name: String
    var baseURL: String
    var username: String

    init(id: UUID = UUID(), name: String, baseURL: String, username: String) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.username = username
    }

    var keychainAccount: String {
        "private_library_password_\(id.uuidString)"
    }
}

nonisolated struct SubsonicServerInfo: Equatable, Sendable {
    let version: String
    let type: String?
    let serverVersion: String?
}

nonisolated enum SubsonicAlbumListType: String, CaseIterable, Identifiable, Sendable {
    case newest = "newest"
    case recent = "recent"
    case frequent = "frequent"
    case alphabeticalByName = "alphabeticalByName"
    case random = "random"

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .newest: return "最新入库"
        case .recent: return "最近播放"
        case .frequent: return "最常播放"
        case .alphabeticalByName: return "按名称排序"
        case .random: return "随机漫游"
        }
    }
}

nonisolated enum PrivateLibraryError: LocalizedError, Equatable, Sendable {
    case invalidServerURL
    case missingCredentials
    case networkFailure(String)
    case serverError(code: Int, message: String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidServerURL:
            return "请输入有效的 http 或 https 服务器地址"
        case .missingCredentials:
            return "请填写完整的用户名与密码"
        case .networkFailure(let detail):
            return "无法连接到服务器：\(detail)"
        case .serverError(let code, let message):
            return "服务器返回错误 (\(code))：\(message)"
        case .invalidResponse:
            return "服务器返回了无法解析的 Subsonic 响应"
        }
    }
}

// MARK: - Domain Models

nonisolated struct PrivateAlbum: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let artist: String
    let artistId: String?
    let coverArtId: String?
    let songCount: Int
    let durationSec: Int
    let year: Int?
}

nonisolated struct PrivateArtist: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let albumCount: Int
    let coverArtId: String?
}

nonisolated struct PrivatePlaylist: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let songCount: Int
    let durationSec: Int
    let coverArtId: String?
    let comment: String?
}

nonisolated struct PrivateTrack: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let albumId: String?
    let artistId: String?
    let coverArtId: String?
    let durationSec: Int
    let bitRateKbps: Int?
    let suffix: String?
    let trackNumber: Int?
    let sizeBytes: Int64?
}

nonisolated struct PrivateSearchResult: Equatable, Sendable {
    let songs: [PrivateTrack]
    let albums: [PrivateAlbum]
    let artists: [PrivateArtist]
}

// MARK: - Library Source Provider Protocol

nonisolated protocol LibrarySourceProvider: Sendable {
    func ping() async throws -> SubsonicServerInfo
    func fetchAlbums(type: SubsonicAlbumListType, size: Int, offset: Int) async throws -> [PrivateAlbum]
    func fetchAlbumDetail(id: String) async throws -> (album: PrivateAlbum, songs: [PrivateTrack])
    func fetchArtists() async throws -> [PrivateArtist]
    func fetchArtistDetail(id: String) async throws -> (artist: PrivateArtist, albums: [PrivateAlbum])
    func fetchPlaylists() async throws -> [PrivatePlaylist]
    func fetchPlaylistSongs(id: String) async throws -> [PrivateTrack]
    func search(query: String) async throws -> PrivateSearchResult
    func streamURL(for trackId: String, maxBitRateKbps: Int?) -> URL?
    func coverArtURL(for coverArtId: String, size: Int) -> URL?
    func fetchLyrics(artist: String, title: String) async throws -> String?
}
