//
//  SongDownloadManager.swift
//  glMusic-ios
//
//  Created by go love on 12/12/26.
//

import Foundation
import NeteaseCloudMusicAPI
import Observation
import SwiftData
import UIKit

enum SongDownloadState: Equatable, Sendable {
    case idle
    case queued
    case downloading(Double)
    case downloaded
    case failed(String)

    var isInProgress: Bool {
        switch self {
        case .queued, .downloading:
            return true
        default:
            return false
        }
    }
}

@MainActor
@Observable
final class SongDownloadManager {
    private static let indexStorageKey = "ncm_downloaded_song_files_v1"

    private let defaults: UserDefaults
    private var activeTasks: [Int: Task<Void, Never>] = [:]
    private var pendingQueue: [(song: NCMSong, service: any SongPlayURLProviding, qualityLabel: String?, modelContext: ModelContext)] = []
    private var runningCount = 0
    private let maxConcurrentDownloads = 2

    private(set) var statesBySongId: [Int: SongDownloadState] = [:]
    private(set) var downloadedFileNamesBySongId: [Int: String] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        loadPersistedIndex()
    }

    // MARK: - Queries

    func state(for song: NCMSong) -> SongDownloadState {
        if song.isLocal {
            return .downloaded
        }
        if let state = statesBySongId[song.id] {
            return state
        }
        if localFileURL(forSongId: song.id) != nil {
            return .downloaded
        }
        return .idle
    }

    func isDownloaded(_ song: NCMSong) -> Bool {
        if song.isLocal { return true }
        return localFileURL(forSongId: song.id) != nil
    }

    func localFileURL(forSongId songId: Int) -> URL? {
        guard songId > 0, let fileName = downloadedFileNamesBySongId[songId] else {
            return nil
        }
        let url = LocalMusicStorage.fileURL(for: fileName)
        if FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }

    var downloadedCount: Int {
        downloadedFileNamesBySongId.count
    }

    // MARK: - Sync & Cleanup

    func syncWithModelContext(_ modelContext: ModelContext) {
        let descriptor = FetchDescriptor<LocalTrack>()
        guard let tracks = try? modelContext.fetch(descriptor) else { return }

        var synced: [Int: String] = [:]
        for track in tracks {
            guard let songId = track.sourceSongId, songId > 0 else { continue }
            let url = LocalMusicStorage.fileURL(for: track.fileName)
            if FileManager.default.fileExists(atPath: url.path) {
                synced[songId] = track.fileName
            }
        }

        downloadedFileNamesBySongId = synced
        persistIndex()

        // Refresh downloaded states while preserving active downloads
        for (songId, state) in statesBySongId where state == .downloaded && synced[songId] == nil {
            statesBySongId[songId] = .idle
        }
        for songId in synced.keys {
            statesBySongId[songId] = .downloaded
        }
    }

    func handleDeletedLocalTrack(sourceSongId: Int?) {
        guard let songId = sourceSongId, songId > 0 else { return }
        downloadedFileNamesBySongId.removeValue(forKey: songId)
        persistIndex()
        if statesBySongId[songId] == .downloaded {
            statesBySongId[songId] = .idle
        }
    }

    // MARK: - Download Actions

    func download(
        song: NCMSong,
        using service: any SongPlayURLProviding,
        qualityLabel: String? = nil,
        modelContext: ModelContext
    ) {
        guard !song.isLocal, song.id > 0 else { return }
        if isDownloaded(song) {
            statesBySongId[song.id] = .downloaded
            return
        }
        if state(for: song).isInProgress {
            return
        }

        statesBySongId[song.id] = .queued
        pendingQueue.append((song, service, qualityLabel, modelContext))
        drainQueue()
    }

    func downloadAll(
        _ songs: [NCMSong],
        using service: any SongPlayURLProviding,
        qualityLabel: String? = nil,
        modelContext: ModelContext
    ) {
        for song in songs {
            download(song: song, using: service, qualityLabel: qualityLabel, modelContext: modelContext)
        }
    }

    func cancelDownload(songId: Int) {
        pendingQueue.removeAll { $0.song.id == songId }
        activeTasks[songId]?.cancel()
        activeTasks.removeValue(forKey: songId)
        if statesBySongId[songId]?.isInProgress == true {
            statesBySongId[songId] = .idle
        }
    }

    func deleteDownload(songId: Int, modelContext: ModelContext) {
        cancelDownload(songId: songId)
        if let fileName = downloadedFileNamesBySongId.removeValue(forKey: songId) {
            LocalMusicStorage.removeAudioFile(named: fileName)
        }
        persistIndex()
        statesBySongId[songId] = .idle

        let descriptor = FetchDescriptor<LocalTrack>(
            predicate: #Predicate { $0.sourceSongId == songId }
        )
        if let matching = try? modelContext.fetch(descriptor) {
            for track in matching {
                LocalMusicStorage.removeAudioFile(named: track.fileName)
                modelContext.delete(track)
            }
            try? modelContext.save()
        }
    }

    func deleteAllDownloads(modelContext: ModelContext) {
        for songId in Array(activeTasks.keys) {
            cancelDownload(songId: songId)
        }
        pendingQueue.removeAll()

        let descriptor = FetchDescriptor<LocalTrack>(
            predicate: #Predicate { $0.sourceSongId != nil }
        )
        if let tracks = try? modelContext.fetch(descriptor) {
            for track in tracks {
                LocalMusicStorage.removeAudioFile(named: track.fileName)
                modelContext.delete(track)
            }
            try? modelContext.save()
        }

        for fileName in downloadedFileNamesBySongId.values {
            LocalMusicStorage.removeAudioFile(named: fileName)
        }
        downloadedFileNamesBySongId.removeAll()
        persistIndex()

        for (songId, state) in statesBySongId where state == .downloaded {
            statesBySongId[songId] = .idle
        }
    }

    // MARK: - Queue Execution

    private func drainQueue() {
        while runningCount < maxConcurrentDownloads, !pendingQueue.isEmpty {
            let item = pendingQueue.removeFirst()
            let songId = item.song.id
            runningCount += 1
            statesBySongId[songId] = .downloading(0.02)

            let task = Task { @MainActor [weak self] in
                guard let self else { return }
                await self.performDownload(
                    song: item.song,
                    service: item.service,
                    qualityLabel: item.qualityLabel,
                    modelContext: item.modelContext
                )
                self.activeTasks.removeValue(forKey: songId)
                self.runningCount = max(0, self.runningCount - 1)
                self.drainQueue()
            }
            activeTasks[songId] = task
        }
    }

    private func performDownload(
        song: NCMSong,
        service: any SongPlayURLProviding,
        qualityLabel: String?,
        modelContext: ModelContext
    ) async {
        do {
            guard let playInfo = try await service.fetchSongPlayInfo(
                id: song.id,
                level: nil,
                songTitle: song.name,
                artistName: song.artistsText,
                durationSeconds: song.durationMs / 1000
            ) else {
                if !Task.isCancelled {
                    statesBySongId[song.id] = .failed("未找到可用音源")
                }
                return
            }

            if playInfo.isFreeTrial {
                if !Task.isCancelled {
                    statesBySongId[song.id] = .failed("仅获取到试听片段，请先登录 VIP 或启用解锁音源")
                }
                return
            }
            if Task.isCancelled { return }

            let downloaded = try await AudioFileDownloader.downloadFile(from: playInfo.url) { [weak self] progress in
                Task { @MainActor [weak self] in
                    guard let self, self.statesBySongId[song.id]?.isInProgress == true else { return }
                    self.statesBySongId[song.id] = .downloading(max(0.05, min(0.95, progress)))
                }
            }

            if Task.isCancelled {
                try? FileManager.default.removeItem(at: downloaded.tempURL)
                return
            }

            let ext = LocalMusicStorage.resolveAudioExtension(
                suggestedFilename: downloaded.suggestedFilename,
                mimeType: downloaded.mimeType,
                sourceURL: playInfo.url
            )
            let fileName = "\(song.id)_\(UUID().uuidString).\(ext)"
            let destURL = LocalMusicStorage.fileURL(for: fileName)

            do {
                if FileManager.default.fileExists(atPath: destURL.path) {
                    try FileManager.default.removeItem(at: destURL)
                }
                try FileManager.default.moveItem(at: downloaded.tempURL, to: destURL)
            } catch {
                try? FileManager.default.removeItem(at: downloaded.tempURL)
                throw error
            }

            let artworkData = await fetchCompressedArtwork(for: song)
            let inspectedDuration = await LocalMusicStorage.inspectDurationSeconds(at: destURL)
            let durationSeconds = inspectedDuration > 0
                ? inspectedDuration
                : Double(song.durationMs) / 1000.0

            if let ncmService = service as? NCMService,
               let rawLyrics = try? await ncmService.fetchRawLyrics(id: song.id) {
                LocalMusicStorage.saveCachedLyrics(rawLyrics, forAudioFileName: fileName)
            }

            if Task.isCancelled {
                LocalMusicStorage.removeAudioFile(named: fileName)
                return
            }

            let resolvedQuality: String? = {
                if playInfo.isUnblocked, let platform = playInfo.sourcePlatform {
                    return platform
                }
                if let qualityLabel, !qualityLabel.isEmpty {
                    return qualityLabel
                }
                return ext.uppercased()
            }()

            let track = LocalTrack(
                title: song.name,
                artist: song.artistsText,
                album: song.albumName,
                durationSeconds: durationSeconds,
                fileName: fileName,
                artworkData: artworkData,
                sourceSongId: song.id,
                downloadedQuality: resolvedQuality
            )
            modelContext.insert(track)
            try modelContext.save()

            downloadedFileNamesBySongId[song.id] = fileName
            persistIndex()
            statesBySongId[song.id] = .downloaded
        } catch {
            if !Task.isCancelled {
                statesBySongId[song.id] = .failed(error.localizedDescription)
            }
        }
    }

    private func fetchCompressedArtwork(for song: NCMSong) async -> Data? {
        if let local = song.localArtworkData {
            return local
        }
        guard let url = song.artworkLargeURL ?? song.coverURL else {
            return nil
        }
        if let cached = ImageCache.shared.cachedImage(for: url),
           let data = cached.jpegData(compressionQuality: 0.82) {
            return ImageCache.compressedArtworkData(from: data, maxPixelSize: 600)
        }
        if let image = await ImageCache.shared.loadImage(from: url),
           let data = image.jpegData(compressionQuality: 0.82) {
            return ImageCache.compressedArtworkData(from: data, maxPixelSize: 600)
        }
        return nil
    }

    // MARK: - Persistence

    private func loadPersistedIndex() {
        guard let raw = defaults.dictionary(forKey: Self.indexStorageKey) as? [String: String] else {
            downloadedFileNamesBySongId = [:]
            return
        }
        var valid: [Int: String] = [:]
        for (key, fileName) in raw {
            if let songId = Int(key), songId > 0 {
                let url = LocalMusicStorage.fileURL(for: fileName)
                if FileManager.default.fileExists(atPath: url.path) {
                    valid[songId] = fileName
                    statesBySongId[songId] = .downloaded
                }
            }
        }
        downloadedFileNamesBySongId = valid
    }

    private func persistIndex() {
        var dict: [String: String] = [:]
        for (songId, fileName) in downloadedFileNamesBySongId {
            dict[String(songId)] = fileName
        }
        defaults.set(dict, forKey: Self.indexStorageKey)
    }
}

// MARK: - URLSession Download Delegate

private enum AudioFileDownloader {
    struct DownloadedFile: Sendable {
        let tempURL: URL
        let suggestedFilename: String?
        let mimeType: String?
    }

    nonisolated static func downloadFile(
        from url: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> DownloadedFile {
        try await withCheckedThrowingContinuation { continuation in
            let delegate = SessionDelegate(onProgress: onProgress, continuation: continuation)
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 300
            let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
            delegate.session = session

            var request = URLRequest(url: url)
            request.setValue(
                "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148",
                forHTTPHeaderField: "User-Agent"
            )
            let task = session.downloadTask(with: request)
            delegate.task = task
            task.resume()
        }
    }

    private final class SessionDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
        private let onProgress: @Sendable (Double) -> Void
        private var continuation: CheckedContinuation<DownloadedFile, Error>?
        private let lock = NSLock()
        weak var session: URLSession?
        weak var task: URLSessionDownloadTask?

        init(
            onProgress: @escaping @Sendable (Double) -> Void,
            continuation: CheckedContinuation<DownloadedFile, Error>
        ) {
            self.onProgress = onProgress
            self.continuation = continuation
        }

        private func finish(with result: Result<DownloadedFile, Error>) {
            lock.lock()
            let cont = continuation
            continuation = nil
            lock.unlock()

            session?.finishTasksAndInvalidate()
            guard let cont else { return }
            switch result {
            case .success(let file):
                cont.resume(returning: file)
            case .failure(let error):
                cont.resume(throwing: error)
            }
        }

        func urlSession(
            _ session: URLSession,
            downloadTask: URLSessionDownloadTask,
            didWriteData bytesWritten: Int64,
            totalBytesWritten: Int64,
            totalBytesExpectedToWrite: Int64
        ) {
            guard totalBytesExpectedToWrite > 0 else { return }
            let fraction = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            onProgress(fraction)
        }

        func urlSession(
            _ session: URLSession,
            downloadTask: URLSessionDownloadTask,
            didFinishDownloadingTo location: URL
        ) {
            let statusCode = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 200
            guard (200..<300).contains(statusCode) else {
                finish(with: .failure(URLError(.badServerResponse)))
                return
            }

            let tempCopy = FileManager.default.temporaryDirectory
                .appendingPathComponent("dl_\(UUID().uuidString)")
            do {
                try FileManager.default.copyItem(at: location, to: tempCopy)
                let file = DownloadedFile(
                    tempURL: tempCopy,
                    suggestedFilename: downloadTask.response?.suggestedFilename,
                    mimeType: downloadTask.response?.mimeType
                )
                finish(with: .success(file))
            } catch {
                finish(with: .failure(error))
            }
        }

        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            didCompleteWithError error: Error?
        ) {
            if let error {
                finish(with: .failure(error))
            }
        }
    }
}
