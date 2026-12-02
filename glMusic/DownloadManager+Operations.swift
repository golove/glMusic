//
//  DownloadManager+Operations.swift
//  glMusic
//
//  Created by go love on 10/29/26.
//

import Foundation
import SwiftUI

extension DownloadManager {
    // MARK: - Download Operations & Queue Control

    func downloadSong(_ song: APISong) {
        if isDownloaded(song.id) || isDownloading(song.id) { return }

        if !waitingSongIds.contains(song.id) {
            waitingQueue.append(song)
            waitingSongIds.insert(song.id)
            updateDownloadingSongIds()
        }
        processQueue()
    }

    func downloadAll(_ songs: [APISong]) {
        let toQueue = songs.filter { !isDownloaded($0.id) && !isDownloading($0.id) }
        guard !toQueue.isEmpty else { return }

        for song in toQueue {
            if !waitingSongIds.contains(song.id) {
                waitingQueue.append(song)
                waitingSongIds.insert(song.id)
            }
        }
        updateDownloadingSongIds()
        processQueue()
    }

    func processQueue() {
        while activeSongIds.count < maxConcurrentDownloads && !waitingQueue.isEmpty {
            let song = waitingQueue.removeFirst()
            waitingSongIds.remove(song.id)
            activeSongIds.insert(song.id)
            updateDownloadingSongIds()

            self.activeDownloads[song.id] = 0.02
            self.downloadErrors.removeValue(forKey: song.id)

            Task {
                await startDownloadTask(for: song)
            }
        }
    }

    func finishActiveTask(for songId: Int) {
        lastProgressReportTime.removeValue(forKey: songId)
        guard activeSongIds.remove(songId) != nil else { return }
        updateDownloadingSongIds()
        pendingItems.removeValue(forKey: songId)
        downloadTasks.removeValue(forKey: songId)
        processQueue()
    }

    func startDownloadTask(for song: APISong) async {
        do {
            // 1. 获取音频 URL（优先最高品质 lossless → exhigh → standard，灰色歌曲 Unblock 匹配）
            var urlStr = try await NetworkManager.shared.songURL(id: song.id, level: "lossless")
            if urlStr == nil || urlStr?.isEmpty == true {
                urlStr = try await NetworkManager.shared.songURL(id: song.id, level: "exhigh")
            }
            if urlStr == nil || urlStr?.isEmpty == true {
                urlStr = try await NetworkManager.shared.songURL(id: song.id, level: "standard")
            }
            if urlStr == nil || urlStr?.isEmpty == true {
                urlStr = try await NetworkManager.shared.songURLMatch(id: song.id)
            }

            guard let finalUrl = urlStr, !finalUrl.isEmpty,
                  let remoteAudioURL = URL(string: finalUrl) else {
                throw NSError(
                    domain: "DownloadManager",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "无法获取可下载的音频播放源"]
                )
            }

            // 检查在此异步网络阶段是否已被用户取消
            guard activeSongIds.contains(song.id) else { return }

            // 2. 推断音频文件扩展名
            let ext = remoteAudioURL.pathExtension.isEmpty ? "mp3" : remoteAudioURL.pathExtension
            let safeTitle = sanitizeFileName("\(song.id)_\(song.name) - \(song.displayArtist)")
            let audioFileName = "\(safeTitle).\(ext)"
            let audioDestination = downloadsDirectory.appendingPathComponent(audioFileName)

            // 3. 异步下载歌词并保存为本地 .lrc 文件
            var lyricFileName: String?
            if let lyricResp = try? await NetworkManager.shared.lyrics(id: song.id),
               let lrcText = lyricResp.lrc?.lyric, !lrcText.isEmpty {
                let lrcName = "\(song.id)_\(sanitizeFileName(song.name)).lrc"
                let lrcURL = downloadsDirectory.appendingPathComponent(lrcName)
                try? lrcText.write(to: lrcURL, atomically: true, encoding: .utf8)
                lyricFileName = lrcName

                // 若有双语翻译歌词，一并保存
                if let transText = lyricResp.tlyric?.lyric, !transText.isEmpty {
                    let transURL = downloadsDirectory.appendingPathComponent("\(song.id)_trans.lrc")
                    try? transText.write(to: transURL, atomically: true, encoding: .utf8)
                }
            }

            // 4. 异步下载封面并保存为本地图片
            var coverFileName: String?
            if let coverUrlStr = song.coverUrl, let coverRemoteURL = URL(string: coverUrlStr) {
                if let (coverData, _) = try? await URLSession.shared.data(from: coverRemoteURL) {
                    let covName = "\(song.id)_cover.jpg"
                    let covURL = downloadsDirectory.appendingPathComponent(covName)
                    try? coverData.write(to: covURL)
                    coverFileName = covName
                }
            }

            // 再次检查在此异步网络阶段是否已被用户取消
            guard activeSongIds.contains(song.id) else { return }

            // 5. 构建元数据模型
            let downloadedSong = DownloadedSong(
                id: song.id,
                name: song.name,
                artist: song.displayArtist,
                album: song.displayAlbum,
                coverUrl: song.coverUrl,
                durationMs: song.durationMs,
                fileName: audioFileName,
                localCoverName: coverFileName,
                localLyricName: lyricFileName,
                fileSize: 0,
                downloadedAt: Date()
            )

            // 6. 创建后台下载任务
            let task = urlSession.downloadTask(with: remoteAudioURL)
            task.taskDescription = "\(song.id)"

            pendingItems[song.id] = (downloadedSong, audioDestination)
            downloadTasks[song.id] = task

            task.resume()
        } catch {
            self.activeDownloads.removeValue(forKey: song.id)
            self.downloadErrors[song.id] = error.localizedDescription
            finishActiveTask(for: song.id)
        }
    }

    func cancelDownload(_ songId: Int) {
        waitingQueue.removeAll(where: { $0.id == songId })
        waitingSongIds.remove(songId)
        updateDownloadingSongIds()
        lastProgressReportTime.removeValue(forKey: songId)

        let task = downloadTasks.removeValue(forKey: songId)
        pendingItems.removeValue(forKey: songId)
        task?.cancel()

        activeDownloads.removeValue(forKey: songId)
        downloadErrors.removeValue(forKey: songId)
        finishActiveTask(for: songId)
    }

    // MARK: - Deletion & Management

    func deleteDownload(_ songId: Int) {
        if let idx = downloadedSongs.firstIndex(where: { $0.id == songId }) {
            guard downloadedSongs.indices.contains(idx) else { return }
            let song = downloadedSongs[idx]
            // 删除音频
            let audioURL = downloadsDirectory.appendingPathComponent(song.fileName)
            try? FileManager.default.removeItem(at: audioURL)
            // 删除歌词及翻译
            if let lrc = song.localLyricName {
                try? FileManager.default.removeItem(at: downloadsDirectory.appendingPathComponent(lrc))
                let transLrc = downloadsDirectory.appendingPathComponent("\(song.id)_trans.lrc")
                try? FileManager.default.removeItem(at: transLrc)
            }
            // 删除封面
            if let cov = song.localCoverName {
                try? FileManager.default.removeItem(at: downloadsDirectory.appendingPathComponent(cov))
            }
            downloadedSongs.remove(at: idx)
            saveMetadata()
        }
    }

    func clearAllDownloads() {
        for song in downloadedSongs {
            let audioURL = downloadsDirectory.appendingPathComponent(song.fileName)
            try? FileManager.default.removeItem(at: audioURL)
            if let lrc = song.localLyricName {
                try? FileManager.default.removeItem(at: downloadsDirectory.appendingPathComponent(lrc))
                let transLrc = downloadsDirectory.appendingPathComponent("\(song.id)_trans.lrc")
                try? FileManager.default.removeItem(at: transLrc)
            }
            if let cov = song.localCoverName {
                try? FileManager.default.removeItem(at: downloadsDirectory.appendingPathComponent(cov))
            }
        }
        downloadedSongs.removeAll()
        saveMetadata()
    }

    func revealInFinder(_ songId: Int) {
        if let song = downloadedSongs.first(where: { $0.id == songId }) {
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
