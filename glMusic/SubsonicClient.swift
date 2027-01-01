//
//  SubsonicClient.swift
//  glMusic
//
//  Created by go love on 12/28/26.
//

import Foundation
import CryptoKit

/// OpenSubsonic / Subsonic REST API 1.16.1 客户端（兼容 Navidrome / Airsonic / Gonic / Jellyfin 插件）
nonisolated final class SubsonicClient: LibrarySourceProvider, @unchecked Sendable {
    static let apiVersion = "1.16.1"
    static let clientName = "glMusic"

    let baseURL: String
    let username: String
    private let password: String
    private let session: URLSession
    private let ownsSession: Bool
    private let sessionSalt: String = String(UUID().uuidString.prefix(12)).lowercased()

    init(baseURL: String, username: String, password: String, session: URLSession? = nil) {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        self.baseURL = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        self.username = username
        self.password = password
        if let session {
            self.session = session
            self.ownsSession = false
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 30
            self.session = URLSession(configuration: config)
            self.ownsSession = true
        }
    }

    deinit {
        if ownsSession {
            session.finishTasksAndInvalidate()
        }
    }

    // MARK: - Auth & URL Construction

    static func md5Hex(of input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func makeAuthQueryItems(username: String, password: String, salt: String? = nil) -> [URLQueryItem] {
        let resolvedSalt = salt ?? String(UUID().uuidString.prefix(12)).lowercased()
        let token = md5Hex(of: password + resolvedSalt)
        return [
            URLQueryItem(name: "u", value: username),
            URLQueryItem(name: "t", value: token),
            URLQueryItem(name: "s", value: resolvedSalt),
            URLQueryItem(name: "v", value: apiVersion),
            URLQueryItem(name: "c", value: clientName),
            URLQueryItem(name: "f", value: "json")
        ]
    }

    func endpointURL(path: String, extraItems: [URLQueryItem] = [], salt: String? = nil) -> URL? {
        let cleanPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard var components = URLComponents(string: "\(baseURL)/rest/\(cleanPath)") else {
            return nil
        }
        var items = Self.makeAuthQueryItems(username: username, password: password, salt: salt)
        items.append(contentsOf: extraItems)
        components.queryItems = items
        return components.url
    }

    // MARK: - Low-Level Request

    private func requestJSON(path: String, queryItems: [URLQueryItem] = []) async throws -> [String: Any] {
        guard let url = endpointURL(path: path, extraItems: queryItems) else {
            throw PrivateLibraryError.invalidServerURL
        }
        let data: Data
        do {
            let (respData, _) = try await session.data(from: url)
            data = respData
        } catch {
            throw PrivateLibraryError.networkFailure(error.localizedDescription)
        }
        return try Self.parseSubsonicEnvelope(from: data)
    }

    static func parseSubsonicEnvelope(from data: Data) throws -> [String: Any] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let envelope = root["subsonic-response"] as? [String: Any] else {
            throw PrivateLibraryError.invalidResponse
        }
        let status = envelope["status"] as? String ?? ""
        if status != "ok" {
            let errObj = envelope["error"] as? [String: Any]
            let code = errObj?["code"] as? Int ?? -1
            let msg = errObj?["message"] as? String ?? "未知错误"
            throw PrivateLibraryError.serverError(code: code, message: msg)
        }
        return envelope
    }

    // MARK: - LibrarySourceProvider

    func ping() async throws -> SubsonicServerInfo {
        let env = try await requestJSON(path: "ping.view")
        return SubsonicServerInfo(
            version: env["version"] as? String ?? Self.apiVersion,
            type: env["type"] as? String,
            serverVersion: env["serverVersion"] as? String
        )
    }

    func fetchAlbums(type: SubsonicAlbumListType = .newest, size: Int = 50, offset: Int = 0) async throws -> [PrivateAlbum] {
        let env = try await requestJSON(path: "getAlbumList2.view", queryItems: [
            URLQueryItem(name: "type", value: type.rawValue),
            URLQueryItem(name: "size", value: "\(size)"),
            URLQueryItem(name: "offset", value: "\(offset)")
        ])
        let list = (env["albumList2"] as? [String: Any])?["album"] as? [[String: Any]] ?? []
        return list.compactMap(Self.parseAlbum)
    }

    func fetchAlbumDetail(id: String) async throws -> (album: PrivateAlbum, songs: [PrivateTrack]) {
        let env = try await requestJSON(path: "getAlbum.view", queryItems: [
            URLQueryItem(name: "id", value: id)
        ])
        guard let albumDict = env["album"] as? [String: Any],
              let album = Self.parseAlbum(albumDict) else {
            throw PrivateLibraryError.invalidResponse
        }
        let rawSongs = albumDict["song"] as? [[String: Any]] ?? []
        return (album, rawSongs.compactMap(Self.parseTrack))
    }

    func fetchArtists() async throws -> [PrivateArtist] {
        let env = try await requestJSON(path: "getArtists.view")
        let indices = (env["artists"] as? [String: Any])?["index"] as? [[String: Any]] ?? []
        var result: [PrivateArtist] = []
        for group in indices {
            let items = group["artist"] as? [[String: Any]] ?? []
            for item in items {
                if let artist = Self.parseArtist(item) {
                    result.append(artist)
                }
            }
        }
        return result
    }

    func fetchArtistDetail(id: String) async throws -> (artist: PrivateArtist, albums: [PrivateAlbum]) {
        let env = try await requestJSON(path: "getArtist.view", queryItems: [
            URLQueryItem(name: "id", value: id)
        ])
        guard let artistDict = env["artist"] as? [String: Any],
              let artist = Self.parseArtist(artistDict) else {
            throw PrivateLibraryError.invalidResponse
        }
        let rawAlbums = artistDict["album"] as? [[String: Any]] ?? []
        return (artist, rawAlbums.compactMap(Self.parseAlbum))
    }

    func fetchPlaylists() async throws -> [PrivatePlaylist] {
        let env = try await requestJSON(path: "getPlaylists.view")
        let list = (env["playlists"] as? [String: Any])?["playlist"] as? [[String: Any]] ?? []
        return list.compactMap(Self.parsePlaylist)
    }

    func fetchPlaylistSongs(id: String) async throws -> [PrivateTrack] {
        let env = try await requestJSON(path: "getPlaylist.view", queryItems: [
            URLQueryItem(name: "id", value: id)
        ])
        let entries = (env["playlist"] as? [String: Any])?["entry"] as? [[String: Any]] ?? []
        return entries.compactMap(Self.parseTrack)
    }

    func search(query: String) async throws -> PrivateSearchResult {
        let env = try await requestJSON(path: "search3.view", queryItems: [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "songCount", value: "50"),
            URLQueryItem(name: "albumCount", value: "20"),
            URLQueryItem(name: "artistCount", value: "20")
        ])
        let sr = env["searchResult3"] as? [String: Any] ?? [:]
        let songs = (sr["song"] as? [[String: Any]] ?? []).compactMap(Self.parseTrack)
        let albums = (sr["album"] as? [[String: Any]] ?? []).compactMap(Self.parseAlbum)
        let artists = (sr["artist"] as? [[String: Any]] ?? []).compactMap(Self.parseArtist)
        return PrivateSearchResult(songs: songs, albums: albums, artists: artists)
    }

    func streamURL(for trackId: String, maxBitRateKbps: Int? = nil) -> URL? {
        var extra = [URLQueryItem(name: "id", value: trackId)]
        if let maxBitRateKbps, maxBitRateKbps > 0 {
            extra.append(URLQueryItem(name: "maxBitRate", value: "\(maxBitRateKbps)"))
        }
        return endpointURL(path: "stream.view", extraItems: extra)
    }

    func coverArtURL(for coverArtId: String, size: Int = 300) -> URL? {
        endpointURL(
            path: "getCoverArt.view",
            extraItems: [
                URLQueryItem(name: "id", value: coverArtId),
                URLQueryItem(name: "size", value: "\(size)")
            ],
            salt: sessionSalt
        )
    }

    func fetchLyrics(artist: String, title: String) async throws -> String? {
        let env = try await requestJSON(path: "getLyrics.view", queryItems: [
            URLQueryItem(name: "artist", value: artist),
            URLQueryItem(name: "title", value: title)
        ])
        guard let lyricsObj = env["lyrics"] as? [String: Any],
              let value = lyricsObj["value"] as? String else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - JSON Parsers

    static func parseAlbum(_ dict: [String: Any]) -> PrivateAlbum? {
        guard let id = stringValue(dict["id"]),
              let name = dict["name"] as? String ?? dict["title"] as? String else { return nil }
        return PrivateAlbum(
            id: id,
            name: name,
            artist: dict["artist"] as? String ?? "未知艺人",
            artistId: stringValue(dict["artistId"]),
            coverArtId: stringValue(dict["coverArt"]),
            songCount: intValue(dict["songCount"]) ?? 0,
            durationSec: intValue(dict["duration"]) ?? 0,
            year: intValue(dict["year"])
        )
    }

    static func parseArtist(_ dict: [String: Any]) -> PrivateArtist? {
        guard let id = stringValue(dict["id"]),
              let name = dict["name"] as? String else { return nil }
        return PrivateArtist(
            id: id,
            name: name,
            albumCount: intValue(dict["albumCount"]) ?? 0,
            coverArtId: stringValue(dict["coverArt"])
        )
    }

    static func parsePlaylist(_ dict: [String: Any]) -> PrivatePlaylist? {
        guard let id = stringValue(dict["id"]),
              let name = dict["name"] as? String else { return nil }
        return PrivatePlaylist(
            id: id,
            name: name,
            songCount: intValue(dict["songCount"]) ?? 0,
            durationSec: intValue(dict["duration"]) ?? 0,
            coverArtId: stringValue(dict["coverArt"]),
            comment: dict["comment"] as? String
        )
    }

    static func parseTrack(_ dict: [String: Any]) -> PrivateTrack? {
        guard let id = stringValue(dict["id"]),
              let title = dict["title"] as? String else { return nil }
        return PrivateTrack(
            id: id,
            title: title,
            artist: dict["artist"] as? String ?? "未知艺人",
            album: dict["album"] as? String ?? "",
            albumId: stringValue(dict["albumId"]),
            artistId: stringValue(dict["artistId"]),
            coverArtId: stringValue(dict["coverArt"]),
            durationSec: intValue(dict["duration"]) ?? 0,
            bitRateKbps: intValue(dict["bitRate"]),
            suffix: dict["suffix"] as? String,
            trackNumber: intValue(dict["track"]),
            sizeBytes: int64Value(dict["size"])
        )
    }

    private static func stringValue(_ raw: Any?) -> String? {
        if let s = raw as? String, !s.isEmpty { return s }
        if let n = raw as? Int { return "\(n)" }
        return nil
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let n = raw as? Int { return n }
        if let s = raw as? String { return Int(s) }
        return nil
    }

    private static func int64Value(_ raw: Any?) -> Int64? {
        if let n = raw as? Int64 { return n }
        if let n = raw as? Int { return Int64(n) }
        if let s = raw as? String { return Int64(s) }
        return nil
    }
}
