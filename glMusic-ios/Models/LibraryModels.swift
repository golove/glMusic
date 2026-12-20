//
//  LibraryModels.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import AVFoundation
import Foundation
import SwiftData

// MARK: - Local Imported Audio Track

@Model
final class LocalTrack {
    @Attribute(.unique) var id: UUID
    var title: String
    var artist: String
    var album: String
    var durationSeconds: Double
    var fileName: String
    var artworkData: Data?
    var addedAt: Date
    var sourceSongId: Int?
    var downloadedQuality: String?

    init(
        id: UUID = UUID(),
        title: String,
        artist: String = "未知歌手",
        album: String = "",
        durationSeconds: Double = 0,
        fileName: String,
        artworkData: Data? = nil,
        addedAt: Date = .now,
        sourceSongId: Int? = nil,
        downloadedQuality: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.durationSeconds = durationSeconds
        self.fileName = fileName
        self.artworkData = artworkData
        self.addedAt = addedAt
        self.sourceSongId = sourceSongId
        self.downloadedQuality = downloadedQuality
    }

    var rawFileURL: URL {
        LocalMusicStorage.fileURL(for: fileName)
    }

    var fileURL: URL? {
        let url = rawFileURL
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Deterministic negative ID across app launches derived from UUID bytes (FNV-1a).
    var stableSongId: Int {
        var hash: UInt64 = 14_695_981_039_346_656_037
        withUnsafeBytes(of: id.uuid) { bytes in
            for byte in bytes {
                hash ^= UInt64(byte)
                hash &*= 1_099_511_628_211
            }
        }
        let positive = Int(bitPattern: UInt(truncatingIfNeeded: hash & 0x3FFF_FFFF_FFFF_FFFF))
        return -(max(1, positive))
    }

    func toPlayableSong() -> NCMSong {
        NCMSong(
            id: stableSongId,
            name: title,
            artistsText: artist.isEmpty ? "未知歌手" : artist,
            albumName: album,
            durationMs: Int(durationSeconds * 1000),
            localTrackUUID: id,
            localFileURL: rawFileURL,
            localArtworkData: artworkData,
            sourceSongId: sourceSongId
        )
    }
}

// MARK: - Custom Playlists

@Model
final class CustomPlaylist {
    @Attribute(.unique) var id: UUID
    var name: String
    var summary: String
    var isFavorites: Bool
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \SavedPlaylistSong.playlist)
    var songs: [SavedPlaylistSong] = []

    init(
        id: UUID = UUID(),
        name: String,
        summary: String = "",
        isFavorites: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.isFavorites = isFavorites
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var sortedSongs: [SavedPlaylistSong] {
        songs.sorted {
            if $0.orderIndex != $1.orderIndex {
                return $0.orderIndex < $1.orderIndex
            }
            return $0.addedAt < $1.addedAt
        }
    }

    var coverURL: URL? {
        sortedSongs.first.flatMap { NCMFormatters.thumbnailURL(from: $0.coverUrlString, width: 400) }
    }
}

@Model
final class SavedPlaylistSong {
    @Attribute(.unique) var id: UUID
    var songId: Int
    var name: String
    var artistsText: String
    var albumName: String
    var albumId: Int
    var coverUrlString: String
    var durationMs: Int
    var orderIndex: Int
    var addedAt: Date
    var localTrackUUID: UUID?
    var localFileName: String?
    var playlist: CustomPlaylist?

    init(
        id: UUID = UUID(),
        song: NCMSong,
        orderIndex: Int = 0,
        playlist: CustomPlaylist? = nil,
        addedAt: Date = .now
    ) {
        self.id = id
        self.songId = song.id
        self.name = song.name
        self.artistsText = song.artistsText
        self.albumName = song.albumName
        self.albumId = song.albumId
        self.coverUrlString = song.coverUrlString
        self.durationMs = song.durationMs
        self.orderIndex = orderIndex
        self.localTrackUUID = song.localTrackUUID
        self.localFileName = song.localFileURL?.lastPathComponent
        self.playlist = playlist
        self.addedAt = addedAt
    }

    func toNCMSong() -> NCMSong {
        let localURL = localFileName.map { LocalMusicStorage.fileURL(for: $0) }
        return NCMSong(
            id: songId,
            name: name,
            artistsText: artistsText,
            albumName: albumName,
            albumId: albumId,
            coverUrlString: coverUrlString,
            durationMs: durationMs,
            localTrackUUID: localTrackUUID,
            localFileURL: localURL
        )
    }
}

// MARK: - Collected Online Playlists & Albums

@Model
final class SavedOnlinePlaylist {
    @Attribute(.unique) var playlistId: Int
    var name: String
    var coverUrlString: String
    var creatorName: String
    var playCount: Int
    var trackCount: Int
    var savedAt: Date

    init(playlist: NCMPlaylist, savedAt: Date = .now) {
        self.playlistId = playlist.id
        self.name = playlist.name
        self.coverUrlString = playlist.coverUrlString
        self.creatorName = playlist.creatorName ?? ""
        self.playCount = playlist.playCount
        self.trackCount = playlist.trackCount
        self.savedAt = savedAt
    }

    var coverURL: URL? {
        NCMFormatters.thumbnailURL(from: coverUrlString, width: 400)
    }

    var coverLargeURL: URL? {
        NCMFormatters.thumbnailURL(from: coverUrlString, width: 800)
    }
}

@Model
final class SavedAlbum {
    @Attribute(.unique) var albumId: Int
    var name: String
    var artistName: String
    var coverUrlString: String
    var publishDateText: String
    var size: Int
    var savedAt: Date

    init(album: NCMAlbum, savedAt: Date = .now) {
        self.albumId = album.id
        self.name = album.name
        self.artistName = album.artistName
        self.coverUrlString = album.coverUrlString
        self.publishDateText = album.publishDateText
        self.size = album.size
        self.savedAt = savedAt
    }

    var coverURL: URL? {
        NCMFormatters.thumbnailURL(from: coverUrlString, width: 400)
    }

    var coverLargeURL: URL? {
        NCMFormatters.thumbnailURL(from: coverUrlString, width: 800)
    }
}

// MARK: - Library Defaults Helper

enum LibraryDefaults {
    @discardableResult
    static func ensureFavoritesPlaylist(in modelContext: ModelContext) -> CustomPlaylist {
        let descriptor = FetchDescriptor<CustomPlaylist>(
            predicate: #Predicate { $0.isFavorites }
        )
        if let existing = try? modelContext.fetch(descriptor).first {
            return existing
        }
        let fav = CustomPlaylist(name: "我喜欢的音乐", summary: "收藏喜爱的曲目", isFavorites: true)
        modelContext.insert(fav)
        try? modelContext.save()
        return fav
    }
}

// MARK: - Local Music Storage & Metadata Helper

enum LocalMusicStorage {
    nonisolated static let directoryURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("LocalMusic", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }()

    nonisolated static func fileURL(for fileName: String) -> URL {
        directoryURL.appendingPathComponent(fileName)
    }

    nonisolated static func importAudioFile(from sourceURL: URL) async throws -> LocalTrack {
        let metadata = try await Task.detached(priority: .userInitiated) { () -> (title: String, artist: String, album: String, duration: Double, fileName: String, artworkData: Data?) in
            let accessed = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if accessed {
                    sourceURL.stopAccessingSecurityScopedResource()
                }
            }

            let ext = sourceURL.pathExtension
            let uniqueName = "\(UUID().uuidString)\(ext.isEmpty ? "" : ".\(ext)")"
            let destinationURL = directoryURL.appendingPathComponent(uniqueName)

            do {
                try copyCoordinatedFile(from: sourceURL, to: destinationURL)
                let extracted = await extractMetadata(
                    from: destinationURL,
                    fallbackName: sourceURL.deletingPathExtension().lastPathComponent
                )
                let compressedArtwork = extracted.artworkData.flatMap {
                    ImageCache.compressedArtworkData(from: $0, maxPixelSize: 600)
                }
                return (
                    extracted.title,
                    extracted.artist,
                    extracted.album,
                    extracted.duration,
                    uniqueName,
                    compressedArtwork
                )
            } catch {
                try? FileManager.default.removeItem(at: destinationURL)
                throw error
            }
        }.value

        return LocalTrack(
            title: metadata.title,
            artist: metadata.artist,
            album: metadata.album,
            durationSeconds: metadata.duration,
            fileName: metadata.fileName,
            artworkData: metadata.artworkData
        )
    }

    nonisolated private static func copyCoordinatedFile(from sourceURL: URL, to destinationURL: URL) throws {
        var coordinatorError: NSError?
        var copyError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: sourceURL, options: [], error: &coordinatorError) { coordinatedURL in
            do {
                try FileManager.default.copyItem(at: coordinatedURL, to: destinationURL)
            } catch {
                copyError = error
            }
        }
        if let coordinatorError { throw coordinatorError }
        if let copyError { throw copyError }
    }

    nonisolated static func removeAudioFile(named fileName: String) {
        let url = fileURL(for: fileName)
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: lyricCacheURL(forAudioFileName: fileName))
    }

    nonisolated static func lyricCacheURL(forAudioFileName fileName: String) -> URL {
        directoryURL.appendingPathComponent("\(fileName).lyrics.json")
    }

    nonisolated static func saveCachedLyrics(_ raw: NCMRawLyrics, forAudioFileName fileName: String) {
        guard !raw.isEmpty else { return }
        let url = lyricCacheURL(forAudioFileName: fileName)
        guard let data = try? JSONEncoder().encode(raw) else { return }
        try? data.write(to: url, options: .atomic)
    }

    nonisolated static func loadCachedLyrics(forAudioFileName fileName: String) -> NCMLyricPayload? {
        let url = lyricCacheURL(forAudioFileName: fileName)
        guard let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode(NCMRawLyrics.self, from: data) else {
            return nil
        }
        let payload = raw.toPayload()
        return payload.lines.isEmpty ? nil : payload
    }

    nonisolated static func extractEmbeddedLyrics(from audioURL: URL) async -> NCMLyricPayload? {
        guard FileManager.default.fileExists(atPath: audioURL.path) else { return nil }

        let siblingLrcURL = audioURL.deletingPathExtension().appendingPathExtension("lrc")
        if let lrcText = try? String(contentsOf: siblingLrcURL, encoding: .utf8) {
            let trimmed = lrcText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let parsed = NCMLyricParser.parse(lrc: trimmed)
                if !parsed.lines.isEmpty { return parsed }
            }
        }

        let asset = AVURLAsset(url: audioURL)
        if let rawLyrics = try? await asset.load(.lyrics) {
            let trimmed = rawLyrics.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let parsed = NCMLyricParser.parse(lrc: trimmed)
                if !parsed.lines.isEmpty { return parsed }
            }
        }

        if let metadataItems = try? await asset.load(.metadata) {
            for item in metadataItems {
                let isLyricTag: Bool = {
                    if item.identifier == .id3MetadataUnsynchronizedLyric
                        || item.identifier == .iTunesMetadataLyrics {
                        return true
                    }
                    if let keyStr = item.key as? String {
                        let lower = keyStr.lowercased()
                        return lower == "lyrics" || lower == "uslt" || lower == "©lyr" || lower == "unsyncedlyrics"
                    }
                    return false
                }()
                guard isLyricTag else { continue }
                if let text = try? await item.load(.stringValue) {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        let parsed = NCMLyricParser.parse(lrc: trimmed)
                        if !parsed.lines.isEmpty { return parsed }
                    }
                }
            }
        }

        return nil
    }

    nonisolated static func resolveAudioExtension(
        suggestedFilename: String?,
        mimeType: String?,
        sourceURL: URL
    ) -> String {
        let allowed = Set(["mp3", "m4a", "flac", "wav", "aac", "ogg", "opus", "aiff"])
        if let suggested = suggestedFilename {
            let ext = URL(fileURLWithPath: suggested).pathExtension.lowercased()
            if allowed.contains(ext) {
                return ext
            }
        }
        let pathExt = sourceURL.pathExtension.lowercased()
        if allowed.contains(pathExt) {
            return pathExt
        }
        if let mime = mimeType?.lowercased() {
            if mime.contains("flac") { return "flac" }
            if mime.contains("mp4") || mime.contains("m4a") || mime.contains("aac") { return "m4a" }
            if mime.contains("wav") { return "wav" }
            if mime.contains("ogg") { return "ogg" }
        }
        return "mp3"
    }

    nonisolated static func inspectDurationSeconds(at url: URL) async -> Double {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration) else { return 0 }
        let secs = CMTimeGetSeconds(duration)
        return (secs.isFinite && secs > 0) ? secs : 0
    }

    nonisolated static func totalStorageBytes() -> Int64 {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }
        return contents.reduce(0) { sum, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sum + Int64(size)
        }
    }

    nonisolated private static func extractMetadata(
        from url: URL,
        fallbackName: String
    ) async -> (title: String, artist: String, album: String, duration: Double, artworkData: Data?) {
        let asset = AVURLAsset(url: url)

        var title = fallbackName
        var artist = "未知歌手"
        var album = ""
        var artworkData: Data?
        var durationSeconds: Double = 0

        if let duration = try? await asset.load(.duration) {
            let secs = CMTimeGetSeconds(duration)
            if secs.isFinite && secs > 0 {
                durationSeconds = secs
            }
        }

        if let items = try? await asset.load(.commonMetadata) {
            for item in items {
                guard let key = item.commonKey else { continue }
                switch key {
                case .commonKeyTitle:
                    if let val = try? await item.load(.stringValue), !val.isEmpty {
                        title = val
                    }
                case .commonKeyArtist:
                    if let val = try? await item.load(.stringValue), !val.isEmpty {
                        artist = val
                    }
                case .commonKeyAlbumName:
                    if let val = try? await item.load(.stringValue), !val.isEmpty {
                        album = val
                    }
                case .commonKeyArtwork:
                    if let data = try? await item.load(.dataValue) {
                        artworkData = data
                    }
                default:
                    break
                }
            }
        }

        return (title, artist, album, durationSeconds, artworkData)
    }
}
