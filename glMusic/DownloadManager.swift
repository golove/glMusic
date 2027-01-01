//
//  DownloadManager.swift
//  glMusic
//
//  Created by go love on 10/29/26.
//

import Foundation
import SwiftUI
import AppKit
import os

// MARK: - Local Lyric Files

nonisolated struct LocalLyricFiles: Sendable, Equatable {
    let yrcURL: URL?
    let lrcURL: URL?
    let translationURL: URL?
    let romanizationURL: URL?
}

// MARK: - Download Manager

@MainActor
@Observable
final class DownloadManager: NSObject, @unchecked Sendable {
    static let shared = DownloadManager()

    // MARK: - Observed UI State

    var downloadedSongs: [DownloadedSong] = []
    var downloadedSongsById: [Int: DownloadedSong] = [:]
    var downloadedSongIds: Set<Int> = []
    var downloadingSongIds: Set<Int> = []
    var failedSongIds: Set<Int> = []

    var activeDownloads: [Int: Double] = [:]
    var downloadErrors: [Int: String] = [:]
    var isImporting: Bool = false
    var importStatusMessage: String?

    /// O(1) 增量维护的统计缓存，彻底消除视图渲染时反复全表 filter/reduce
    private(set) var localImportedCount: Int = 0
    private(set) var remoteDownloadedCount: Int = 0
    private(set) var totalDiskBytes: Int64 = 0

    // MARK: - Non-Observed Internal Bookkeeping

    @ObservationIgnored let maxConcurrentDownloads = 3
    @ObservationIgnored var waitingQueue: [APISong] = []
    @ObservationIgnored var waitingQueueHeadIndex: Int = 0
    @ObservationIgnored var waitingSongIds: Set<Int> = []
    @ObservationIgnored var activeSongIds: Set<Int> = []

    @ObservationIgnored var urlSession: URLSession!
    @ObservationIgnored var downloadTasks: [Int: URLSessionDownloadTask] = [:]
    @ObservationIgnored var setupTasks: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored var pendingItems: [Int: (song: DownloadedSong, destination: URL)] = [:]
    @ObservationIgnored var metadataSaveTask: Task<Void, Never>?
    @ObservationIgnored var metadataSaveGeneration: UInt64 = 0

    /// 非观察态并发本地封面路径表：供 SongCoverThumbnailView.body 零 I/O、零 @Observable 订阅查询
    @ObservationIgnored nonisolated let localCoverIndex = OSAllocatedUnfairLock<[Int: URL]>(initialState: [:])
    /// 非观察态并发本地歌词路径表：供 LyricsService 后台直接查询，消除 @MainActor 切换
    @ObservationIgnored nonisolated let localLyricIndex = OSAllocatedUnfairLock<[Int: LocalLyricFiles]>(initialState: [:])
    @ObservationIgnored nonisolated let delegateProgressThrottle = OSAllocatedUnfairLock<[Int: (time: CFTimeInterval, progress: Double)]>(
        initialState: [:]
    )

    @ObservationIgnored nonisolated let downloadsDirectory: URL

    private var metadataFileURL: URL {
        downloadsDirectory.appendingPathComponent("downloads_metadata.json")
    }

    private nonisolated static let invalidFileNameChars = CharacterSet(charactersIn: "/\\?%*|\"<>:")

    // MARK: - Init

    override init() {
        // 下载目录放应用支持目录，避免启动读文稿文件夹触发系统授权弹窗
        let dir = AppPaths.appSupportFile("Downloads")
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        }
        self.downloadsDirectory = dir

        super.init()

        guard !AppPaths.isPreview, !AppPaths.isRunningTests else { return }

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 600
        self.urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        Task { @MainActor [weak self] in
            await self?.loadSavedMetadataAsync()
        }
    }

    // MARK: - Queries

    func isDownloaded(_ songId: Int) -> Bool {
        downloadedSongIds.contains(songId)
    }

    func isDownloading(_ songId: Int) -> Bool {
        downloadingSongIds.contains(songId)
    }

    func updateDownloadingSongIds() {
        let combined = waitingSongIds.union(activeSongIds)
        if downloadingSongIds != combined {
            downloadingSongIds = combined
        }
    }

    func isFailed(_ songId: Int) -> Bool {
        failedSongIds.contains(songId)
    }

    func setDownloadError(_ message: String, for songId: Int) {
        downloadErrors[songId] = message
        failedSongIds.insert(songId)
    }

    func clearDownloadError(for songId: Int) {
        downloadErrors.removeValue(forKey: songId)
        failedSongIds.remove(songId)
    }

    // MARK: - Mutations (O(1) 同步索引、封面路径表与空间统计)

    func upsertDownloadedSong(_ song: DownloadedSong) {
        if let existing = downloadedSongsById[song.id] {
            adjustStats(removing: existing)
            downloadedSongs.removeAll { $0.id == song.id }
        }
        downloadedSongs.insert(song, at: 0)
        downloadedSongsById[song.id] = song
        downloadedSongIds.insert(song.id)
        adjustStats(adding: song)
        let coverURL = song.localCoverName.map { downloadsDirectory.appendingPathComponent($0) }
        localCoverIndex.withLock { $0[song.id] = coverURL }
        let lyricFiles = makeLocalLyricFiles(for: song)
        localLyricIndex.withLock { $0[song.id] = lyricFiles }
    }

    func upsertDownloadedSongs(_ songs: [DownloadedSong]) {
        guard !songs.isEmpty else { return }
        let replacingIds = Set(songs.map(\.id))
        let replacingFiles = Set(songs.map(\.fileName))
        if !downloadedSongs.isEmpty {
            downloadedSongs.removeAll { existing in
                if replacingIds.contains(existing.id) || replacingFiles.contains(existing.fileName) {
                    adjustStats(removing: existing)
                    downloadedSongsById.removeValue(forKey: existing.id)
                    downloadedSongIds.remove(existing.id)
                    _ = localCoverIndex.withLock { $0.removeValue(forKey: existing.id) }
                    _ = localLyricIndex.withLock { $0.removeValue(forKey: existing.id) }
                    return true
                }
                return false
            }
        }
        downloadedSongs.insert(contentsOf: songs.reversed(), at: 0)
        var coverUpdates: [(Int, URL?)] = []
        var lyricUpdates: [(Int, LocalLyricFiles)] = []
        coverUpdates.reserveCapacity(songs.count)
        lyricUpdates.reserveCapacity(songs.count)
        for song in songs {
            downloadedSongsById[song.id] = song
            downloadedSongIds.insert(song.id)
            adjustStats(adding: song)
            coverUpdates.append((song.id, song.localCoverName.map { downloadsDirectory.appendingPathComponent($0) }))
            lyricUpdates.append((song.id, makeLocalLyricFiles(for: song)))
        }
        let updates = coverUpdates
        localCoverIndex.withLock { table in
            for (id, url) in updates { table[id] = url }
        }
        let lUpdates = lyricUpdates
        localLyricIndex.withLock { table in
            for (id, files) in lUpdates { table[id] = files }
        }
    }

    func removeDownloadedSong(id songId: Int) {
        if let existing = downloadedSongsById.removeValue(forKey: songId) {
            adjustStats(removing: existing)
        }
        downloadedSongs.removeAll { $0.id == songId }
        downloadedSongIds.remove(songId)
        _ = localCoverIndex.withLock { $0.removeValue(forKey: songId) }
        _ = localLyricIndex.withLock { $0.removeValue(forKey: songId) }
    }

    func clearDownloadedSongs() {
        downloadedSongs.removeAll()
        downloadedSongsById.removeAll()
        downloadedSongIds.removeAll()
        localImportedCount = 0
        remoteDownloadedCount = 0
        totalDiskBytes = 0
        localCoverIndex.withLock { $0.removeAll() }
        localLyricIndex.withLock { $0.removeAll() }
    }

    func replaceAllDownloadedSongs(_ songs: [DownloadedSong]) {
        downloadedSongs = songs
        var map: [Int: DownloadedSong] = Dictionary(minimumCapacity: songs.count)
        var ids = Set<Int>(minimumCapacity: songs.count)
        var coverMap: [Int: URL] = [:]
        var lyricMap: [Int: LocalLyricFiles] = [:]
        var localCount = 0
        var remoteCount = 0
        var totalBytes: Int64 = 0

        for song in songs {
            map[song.id] = song
            ids.insert(song.id)
            if song.isLocal { localCount += 1 } else { remoteCount += 1 }
            totalBytes += song.fileSize
            if let coverName = song.localCoverName {
                coverMap[song.id] = downloadsDirectory.appendingPathComponent(coverName)
            }
            lyricMap[song.id] = makeLocalLyricFiles(for: song)
        }
        downloadedSongsById = map
        downloadedSongIds = ids
        localImportedCount = localCount
        remoteDownloadedCount = remoteCount
        totalDiskBytes = totalBytes
        let finalCoverMap = coverMap
        localCoverIndex.withLock { $0 = finalCoverMap }
        let finalLyricMap = lyricMap
        localLyricIndex.withLock { $0 = finalLyricMap }
    }

    private func adjustStats(adding song: DownloadedSong) {
        if song.isLocal { localImportedCount += 1 } else { remoteDownloadedCount += 1 }
        totalDiskBytes += song.fileSize
    }

    private func adjustStats(removing song: DownloadedSong) {
        if song.isLocal {
            localImportedCount = max(0, localImportedCount - 1)
        } else {
            remoteDownloadedCount = max(0, remoteDownloadedCount - 1)
        }
        totalDiskBytes = max(0, totalDiskBytes - song.fileSize)
    }

    // MARK: - Local Asset Lookups (零主线程 FileManager.fileExists 阻塞)

    func localAudioURL(for songId: Int) -> URL? {
        guard let song = downloadedSongsById[songId] else { return nil }
        return downloadsDirectory.appendingPathComponent(song.fileName)
    }

    private nonisolated func makeLocalLyricFiles(for song: DownloadedSong) -> LocalLyricFiles {
        let yrcName = (song.localLyricName?.hasSuffix(".yrc") == true) ? song.localLyricName! : "\(song.id).yrc"
        return LocalLyricFiles(
            yrcURL: downloadsDirectory.appendingPathComponent(yrcName),
            lrcURL: song.localLyricName.map { downloadsDirectory.appendingPathComponent($0) },
            translationURL: downloadsDirectory.appendingPathComponent("\(song.id)_trans.lrc"),
            romanizationURL: downloadsDirectory.appendingPathComponent("\(song.id)_roma.lrc")
        )
    }

    func localLyricFileURLs(for songId: Int) -> LocalLyricFiles {
        guard let song = downloadedSongsById[songId] else {
            return LocalLyricFiles(yrcURL: nil, lrcURL: nil, translationURL: nil, romanizationURL: nil)
        }
        return makeLocalLyricFiles(for: song)
    }

    /// O(1) 无锁/无 @MainActor 切换读取本地歌词路径，供 LyricsService 后台直接调用
    nonisolated func localLyricFileURLsOffMain(for songId: Int) -> LocalLyricFiles {
        localLyricIndex.withLock {
            $0[songId] ?? LocalLyricFiles(yrcURL: nil, lrcURL: nil, translationURL: nil, romanizationURL: nil)
        }
    }

    /// 后台静默回写升级后的逐字歌词（及缺失的翻译/罗马音）到本地离线目录
    nonisolated func saveUpgradedWordLyrics(
        songId: Int,
        yrc: String,
        translation: String?,
        romanization: String?
    ) {
        guard !yrc.isEmpty else { return }
        let dirURL = downloadsDirectory
        Task.detached(priority: .utility) {
            let yrcURL = dirURL.appendingPathComponent("\(songId).yrc")
            try? yrc.write(to: yrcURL, atomically: true, encoding: .utf8)

            let fm = FileManager()
            if let translation, !translation.isEmpty {
                let transURL = dirURL.appendingPathComponent("\(songId)_trans.lrc")
                if !fm.fileExists(atPath: transURL.path) {
                    try? translation.write(to: transURL, atomically: true, encoding: .utf8)
                }
            }
            if let romanization, !romanization.isEmpty {
                let romaURL = dirURL.appendingPathComponent("\(songId)_roma.lrc")
                if !fm.fileExists(atPath: romaURL.path) {
                    try? romanization.write(to: romaURL, atomically: true, encoding: .utf8)
                }
            }
        }
    }

    /// O(1) 纯内存查表返回本地封面路径，彻底消除 SwiftUI 列表每行渲染时的主线程 stat() I/O 与 @Observable 订阅
    nonisolated func localCoverURL(for songId: Int) -> URL? {
        localCoverIndex.withLock { $0[songId] }
    }

    var totalDiskSpaceText: String {
        ByteCountFormatter.string(fromByteCount: totalDiskBytes, countStyle: .file)
    }

    // MARK: - Persistence

    private func loadSavedMetadataAsync() async {
        let metaURL = metadataFileURL
        let dirURL = downloadsDirectory
        let legacyDir = AppPaths.baseDirectory(for: .documentDirectory).appendingPathComponent("Downloads", isDirectory: true)
        let filtered = await Task.detached(priority: .userInitiated) { () -> [DownloadedSong] in
            // 旧版在文稿/Downloads 的文件一次性搬过来（后台线程执行，避免阻塞启动主线程）
            let fm = FileManager()
            if let legacyFiles = try? fm.contentsOfDirectory(at: legacyDir, includingPropertiesForKeys: nil) {
                for file in legacyFiles {
                    let dest = dirURL.appendingPathComponent(file.lastPathComponent)
                    if !fm.fileExists(atPath: dest.path) {
                        try? fm.moveItem(at: file, to: dest)
                    }
                }
            }
            guard fm.fileExists(atPath: metaURL.path),
                  let data = try? Data(contentsOf: metaURL),
                  let items = try? JSONDecoder().decode([DownloadedSong].self, from: data) else {
                return []
            }
            return items.filter { song in
                fm.fileExists(atPath: dirURL.appendingPathComponent(song.fileName).path)
            }
        }.value
        self.replaceAllDownloadedSongs(filtered)
    }

    /// 给旧下载记录回填艺人/专辑 id，列表里才能点击跳转
    func backfillArtistAlbumIds() async {
        let missing = downloadedSongs.filter { $0.id > 0 && ($0.artistId == nil || $0.albumId == nil) }
        guard !missing.isEmpty,
              let details = try? await NetworkManager.shared.songDetail(ids: missing.map(\.id)) else { return }
        let byId = Dictionary(details.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var changed = false
        for song in missing {
            guard let detail = byId[song.id] else { continue }
            var updated = song
            updated.artistId = detail.artists?.first?.id
            updated.albumId = detail.album?.id
            upsertDownloadedSong(updated)
            changed = true
        }
        if changed { saveMetadata() }
    }

    func saveMetadata() {
        metadataSaveGeneration &+= 1
        let generation = metadataSaveGeneration
        let songs = downloadedSongs
        let targetURL = metadataFileURL
        metadataSaveTask?.cancel()
        metadataSaveTask = Task.detached(priority: .background) { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let isLatest = await MainActor.run { [weak self] in
                self?.metadataSaveGeneration == generation
            }
            guard isLatest else { return }
            JSONFileIO.writeAtomic(songs, to: targetURL, logLabel: "保存下载元数据")
        }
    }

    nonisolated static func sanitizeFileName(_ name: String) -> String {
        let cleaned = name.components(separatedBy: invalidFileNameChars).joined(separator: "_")
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count > 100 {
            return String(trimmed.prefix(100))
        }
        return trimmed.isEmpty ? "song" : trimmed
    }
}
