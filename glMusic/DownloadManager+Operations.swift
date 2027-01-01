//
//  DownloadManager+Operations.swift
//  glMusic
//
//  Created by go love on 10/29/26.
//

import Foundation
import SwiftUI
import os

extension DownloadManager {
    // MARK: - Download Operations & Queue Control

    func downloadSong(_ song: APISong) {
        if isDownloaded(song.id) || isDownloading(song.id) { return }
        if waitingSongIds.insert(song.id).inserted {
            waitingQueue.append(song)
            updateDownloadingSongIds()
        }
        processQueue()
    }

    func downloadAll(_ songs: [APISong]) {
        var added = false
        for song in songs where !isDownloaded(song.id) && !isDownloading(song.id) {
            if waitingSongIds.insert(song.id).inserted {
                waitingQueue.append(song)
                added = true
            }
        }
        guard added else { return }
        updateDownloadingSongIds()
        processQueue()
    }

    func processQueue() {
        while activeSongIds.count < maxConcurrentDownloads && waitingQueueHeadIndex < waitingQueue.count {
            let song = waitingQueue[waitingQueueHeadIndex]
            waitingQueueHeadIndex += 1
            if waitingQueueHeadIndex >= waitingQueue.count {
                waitingQueue.removeAll(keepingCapacity: false)
                waitingQueueHeadIndex = 0
            } else if waitingQueueHeadIndex > 64 {
                waitingQueue.removeFirst(waitingQueueHeadIndex)
                waitingQueueHeadIndex = 0
            }

            waitingSongIds.remove(song.id)
            activeSongIds.insert(song.id)
            updateDownloadingSongIds()

            self.activeDownloads[song.id] = 0.02
            clearDownloadError(for: song.id)

            setupTasks[song.id]?.cancel()
            setupTasks[song.id] = Task { [weak self] in
                await self?.startDownloadTask(for: song)
            }
        }
    }

    func finishActiveTask(for songId: Int) {
        _ = delegateProgressThrottle.withLock { $0.removeValue(forKey: songId) }
        setupTasks.removeValue(forKey: songId)
        guard activeSongIds.remove(songId) != nil else { return }
        updateDownloadingSongIds()
        pendingItems.removeValue(forKey: songId)
        downloadTasks.removeValue(forKey: songId)
        processQueue()
    }

    func startDownloadTask(for song: APISong) async {
        defer { setupTasks.removeValue(forKey: song.id) }
        do {
            // songURLWithSpec 内部已包含 VIP 换源与 320K 回退；仅在 lossless 失败时降级一次 standard
            var resolved = try await NetworkManager.shared.songURLWithSpec(
                id: song.id,
                level: "lossless",
                title: song.name,
                artist: song.displayArtist,
                durationMs: song.durationMs
            )
            if (resolved.url == nil || resolved.url?.isEmpty == true) && !Task.isCancelled {
                resolved = try await NetworkManager.shared.songURLWithSpec(
                    id: song.id,
                    level: "standard",
                    title: song.name,
                    artist: song.displayArtist,
                    durationMs: song.durationMs
                )
            }

            guard !Task.isCancelled, activeSongIds.contains(song.id) else { return }

            if resolved.spec.isTrial {
                throw NSError(
                    domain: "DownloadManager",
                    code: -2,
                    userInfo: [NSLocalizedDescriptionKey: "该歌曲仅支持试听片段，暂无完整可下载音源".localized]
                )
            }

            guard let finalUrl = resolved.url, !finalUrl.isEmpty,
                  let remoteAudioURL = URL(string: finalUrl),
                  let scheme = remoteAudioURL.scheme?.lowercased(),
                  scheme == "https" || scheme == "http" else {
                throw NSError(
                    domain: "DownloadManager",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "无法获取可下载的音频播放源"]
                )
            }

            let ext = remoteAudioURL.pathExtension.isEmpty ? "mp3" : remoteAudioURL.pathExtension
            let safeTitle = Self.sanitizeFileName("\(song.id)_\(song.name) - \(song.displayArtist)")
            let audioFileName = "\(safeTitle).\(ext)"
            let audioDestination = downloadsDirectory.appendingPathComponent(audioFileName)

            let downloadedSong = DownloadedSong(
                id: song.id,
                name: song.name,
                artist: song.displayArtist,
                album: song.displayAlbum,
                coverUrl: song.coverUrl,
                durationMs: song.durationMs,
                fileName: audioFileName,
                localCoverName: nil,
                localLyricName: nil,
                fileSize: 0,
                downloadedAt: Date(),
                artistId: song.artists?.first?.id,
                albumId: song.album?.id
            )

            // 立即启动音频流下载，不再串行等待歌词与封面网络请求
            let task = urlSession.downloadTask(with: remoteAudioURL)
            task.taskDescription = "\(song.id)"
            pendingItems[song.id] = (downloadedSong, audioDestination)
            downloadTasks[song.id] = task
            task.resume()

            // 附属歌词与封面在后台与音频下载并行拉取并落盘，完成后回填元数据
            let dirURL = downloadsDirectory
            let coverUrlStr = song.coverUrl
            let songId = song.id
            Task { @MainActor [weak self] in
                async let lyricTask: String? = Self.fetchAndSaveLyrics(song: song, to: dirURL)
                async let coverTask: String? = Self.fetchAndSaveCover(songId: songId, coverUrlStr: coverUrlStr, to: dirURL)
                let (lyricFileName, coverFileName) = await (lyricTask, coverTask)
                guard let self, (lyricFileName != nil || coverFileName != nil) else { return }
                if var pending = self.pendingItems[songId] {
                    pending.song.localLyricName = lyricFileName ?? pending.song.localLyricName
                    pending.song.localCoverName = coverFileName ?? pending.song.localCoverName
                    self.pendingItems[songId] = pending
                } else if var finished = self.downloadedSongsById[songId] {
                    finished.localLyricName = lyricFileName ?? finished.localLyricName
                    finished.localCoverName = coverFileName ?? finished.localCoverName
                    self.upsertDownloadedSong(finished)
                    self.saveMetadata()
                }
            }
        } catch {
            guard !Task.isCancelled, activeSongIds.contains(song.id) else { return }
            self.activeDownloads.removeValue(forKey: song.id)
            setDownloadError(error.localizedDescription, for: song.id)
            finishActiveTask(for: song.id)
        }
    }

    private nonisolated static func fetchAndSaveLyrics(song: APISong, to dirURL: URL) async -> String? {
        let context = LyricTrackContext(
            songId: song.id,
            title: song.name,
            artist: song.displayArtist,
            durationMs: song.durationMs
        )
        let payload = await LyricsService.shared.resolveLyricsPayload(
            for: context,
            preferOnlineWordUpgrade: true,
            forceRefresh: false
        )
        guard !Task.isCancelled else { return nil }

        let yrcText = payload.yrc
        let lrcText = payload.lrc
        let hasYrc = (yrcText?.isEmpty == false)
        let hasLrc = (lrcText?.isEmpty == false)
        guard hasYrc || hasLrc else { return nil }

        let lrcName = "\(song.id)_\(Self.sanitizeFileName(song.name)).lrc"
        if let lrcText, !lrcText.isEmpty {
            try? lrcText.write(to: dirURL.appendingPathComponent(lrcName), atomically: true, encoding: .utf8)
        }
        if let yrcText, !yrcText.isEmpty {
            try? yrcText.write(to: dirURL.appendingPathComponent("\(song.id).yrc"), atomically: true, encoding: .utf8)
        }
        if let transText = payload.translation, !transText.isEmpty {
            try? transText.write(to: dirURL.appendingPathComponent("\(song.id)_trans.lrc"), atomically: true, encoding: .utf8)
        }
        if let romaText = payload.romanization, !romaText.isEmpty {
            try? romaText.write(to: dirURL.appendingPathComponent("\(song.id)_roma.lrc"), atomically: true, encoding: .utf8)
        }
        return hasLrc ? lrcName : "\(song.id).yrc"
    }

    private nonisolated static func fetchAndSaveCover(songId: Int, coverUrlStr: String?, to dirURL: URL) async -> String? {
        guard let coverUrlStr, let coverRemoteURL = URL(string: coverUrlStr),
              let (coverData, response) = try? await URLSession.shared.data(from: coverRemoteURL),
              let httpResp = response as? HTTPURLResponse, (200...299).contains(httpResp.statusCode),
              coverData.count >= 256,
              !Task.isCancelled else {
            return nil
        }
        let covName = "\(songId)_cover.jpg"
        try? coverData.write(to: dirURL.appendingPathComponent(covName), options: .atomic)
        return covName
    }

    func cancelDownload(_ songId: Int) {
        if waitingSongIds.remove(songId) != nil, waitingQueueHeadIndex < waitingQueue.count {
            waitingQueue = waitingQueue[waitingQueueHeadIndex...].filter { $0.id != songId }
            waitingQueueHeadIndex = 0
        }
        updateDownloadingSongIds()
        _ = delegateProgressThrottle.withLock { $0.removeValue(forKey: songId) }

        setupTasks.removeValue(forKey: songId)?.cancel()
        let task = downloadTasks.removeValue(forKey: songId)
        pendingItems.removeValue(forKey: songId)
        task?.cancel()

        activeDownloads.removeValue(forKey: songId)
        clearDownloadError(for: songId)
        finishActiveTask(for: songId)
    }

    // MARK: - Deletion & Management (文件删除卸载至后台线程)

    private nonisolated static func removeFiles(for songs: [DownloadedSong], in directory: URL) {
        let fm = FileManager()
        for song in songs {
            try? fm.removeItem(at: directory.appendingPathComponent(song.fileName))
            if let lrc = song.localLyricName {
                try? fm.removeItem(at: directory.appendingPathComponent(lrc))
            }
            try? fm.removeItem(at: directory.appendingPathComponent("\(song.id)_trans.lrc"))
            try? fm.removeItem(at: directory.appendingPathComponent("\(song.id)_roma.lrc"))
            try? fm.removeItem(at: directory.appendingPathComponent("\(song.id).yrc"))
            if let cov = song.localCoverName {
                try? fm.removeItem(at: directory.appendingPathComponent(cov))
            }
        }
    }

    func deleteDownload(_ songId: Int) {
        guard let song = downloadedSongsById[songId] else { return }
        let dir = downloadsDirectory
        removeDownloadedSong(id: songId)
        saveMetadata()
        Task.detached(priority: .utility) {
            Self.removeFiles(for: [song], in: dir)
        }
    }

    func clearAllDownloads() {
        let songsToRemove = downloadedSongs
        let dir = downloadsDirectory
        clearDownloadedSongs()
        saveMetadata()
        Task.detached(priority: .utility) {
            Self.removeFiles(for: songsToRemove, in: dir)
        }
    }

    func revealInFinder(_ songId: Int) {
        if let song = downloadedSongsById[songId] {
            let fileURL = downloadsDirectory.appendingPathComponent(song.fileName)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                return
            }
        }
        openDownloadsFolder()
    }

    func openDownloadsFolder() {
        NSWorkspace.shared.open(downloadsDirectory)
    }
}
