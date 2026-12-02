//
//  DownloadManager.swift
//  glMusic
//
//  Created by go love on 10/29/26.
//

import Foundation
import SwiftUI
import AppKit

// MARK: - Download Manager

@MainActor
@Observable
final class DownloadManager: NSObject, @unchecked Sendable {
    static let shared = DownloadManager()

    // MARK: - State

    var downloadedSongs: [DownloadedSong] = [] {
        didSet {
            downloadedSongIds = Set(downloadedSongs.map(\.id))
        }
    }
    /// 内存缓存已下载 ID 集合，加速 isDownloaded 频繁查询 (O(1) 替代文件系统 I/O)
    var downloadedSongIds: Set<Int> = []
    /// 独立内存缓存正在排队与正在下载的歌曲 ID 集合
    /// 仅在任务开始、入队、完成、失败或取消时变迁，绝不在高频网络数据包 tick 时变迁，
    /// 彻底消除列表视图因下载进度更新引发的全局重绘风暴。
    var downloadingSongIds: Set<Int> = []

    var activeDownloads: [Int: Double] = [:]       // songId -> progress (0.0 ... 1.0)
    var downloadErrors: [Int: String] = [:]       // songId -> errorMessage
    var isImporting: Bool = false
    var importStatusMessage: String?

    var lastProgressReportTime: [Int: TimeInterval] = [:]

    var localImportedCount: Int {
        downloadedSongs.filter(\.isLocal).count
    }

    var remoteDownloadedCount: Int {
        downloadedSongs.filter { !$0.isLocal }.count
    }

    // MARK: - Concurrency & Queue Management

    let maxConcurrentDownloads = 3
    var waitingQueue: [APISong] = []
    var waitingSongIds: Set<Int> = []
    var activeSongIds: Set<Int> = []

    // MARK: - Internal Tasks & Metadata

    var urlSession: URLSession!
    var downloadTasks: [Int: URLSessionDownloadTask] = [:]
    var pendingItems: [Int: (song: DownloadedSong, destination: URL)] = [:]

    // MARK: - Directory Paths

    /// 沙盒内持久化下载目录 (Documents/Downloads)，启动时初始化一次避免重复 I/O
    let downloadsDirectory: URL

    private var metadataFileURL: URL {
        downloadsDirectory.appendingPathComponent("downloads_metadata.json")
    }

    // MARK: - Init

    override init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("Downloads", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        }
        self.downloadsDirectory = dir

        super.init()

        // Preview 环境下跳过 URLSession 和磁盘元数据加载
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 600
        self.urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        loadSavedMetadata()
    }

    // MARK: - Queries

    /// 极速内存查询已下载状态，无文件系统阻塞
    func isDownloaded(_ songId: Int) -> Bool {
        downloadedSongIds.contains(songId)
    }

    /// 查询歌曲是否正在排队或下载中 (O(1) 离散状态查询，杜绝订阅 activeDownloads 引发全列表高频重绘)
    func isDownloading(_ songId: Int) -> Bool {
        downloadingSongIds.contains(songId)
    }

    func isWaiting(_ songId: Int) -> Bool {
        waitingSongIds.contains(songId)
    }

    func updateDownloadingSongIds() {
        let combined = waitingSongIds.union(activeSongIds)
        if downloadingSongIds != combined {
            downloadingSongIds = combined
        }
    }

    func downloadProgress(_ songId: Int) -> Double? {
        activeDownloads[songId]
    }

    func downloadStatus(_ songId: Int) -> DownloadStatus {
        if isDownloaded(songId) {
            return .downloaded
        }
        if let prog = activeDownloads[songId] {
            return .downloading(progress: prog)
        }
        if isWaiting(songId) {
            return .waiting
        }
        if let err = downloadErrors[songId] {
            return .failed(error: err)
        }
        return .notDownloaded
    }

    /// 获取本地已下载的音频文件路径 (存在则返回，用于 PlayerManager 离线播放)
    func localAudioURL(for songId: Int) -> URL? {
        guard let song = downloadedSongs.first(where: { $0.id == songId }) else { return nil }
        let fileURL = downloadsDirectory.appendingPathComponent(song.fileName)
        return FileManager.default.fileExists(atPath: fileURL.path) ? fileURL : nil
    }

    /// 获取本地已下载的歌词文本 (存在则返回)
    func localLyrics(for songId: Int) -> String? {
        guard let song = downloadedSongs.first(where: { $0.id == songId }),
              let lrcName = song.localLyricName else { return nil }
        let lrcURL = downloadsDirectory.appendingPathComponent(lrcName)
        return try? String(contentsOf: lrcURL, encoding: .utf8)
    }

    /// 获取本地已下载的歌词翻译文本 (存在则返回)
    func localTranslation(for songId: Int) -> String? {
        let transURL = downloadsDirectory.appendingPathComponent("\(songId)_trans.lrc")
        return try? String(contentsOf: transURL, encoding: .utf8)
    }

    /// 获取本地已下载的封面图片路径
    func localCoverURL(for songId: Int) -> URL? {
        guard let song = downloadedSongs.first(where: { $0.id == songId }),
              let coverName = song.localCoverName else { return nil }
        let coverURL = downloadsDirectory.appendingPathComponent(coverName)
        return FileManager.default.fileExists(atPath: coverURL.path) ? coverURL : nil
    }

    var totalDiskSpaceText: String {
        let total = downloadedSongs.reduce(Int64(0)) { $0 + $1.fileSize }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    // MARK: - Persistence

    private func loadSavedMetadata() {
        guard FileManager.default.fileExists(atPath: metadataFileURL.path),
              let data = try? Data(contentsOf: metadataFileURL),
              let items = try? JSONDecoder().decode([DownloadedSong].self, from: data) else {
            return
        }

        // 过滤掉磁盘上已被删除的遗留项
        self.downloadedSongs = items.filter { song in
            let path = downloadsDirectory.appendingPathComponent(song.fileName).path
            return FileManager.default.fileExists(atPath: path)
        }
    }

    func saveMetadata() {
        let songs = downloadedSongs
        let targetURL = metadataFileURL
        Task.detached(priority: .background) {
            if let data = try? JSONEncoder().encode(songs) {
                try? data.write(to: targetURL, options: .atomic)
            }
        }
    }

    func sanitizeFileName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        let cleaned = name.components(separatedBy: invalid).joined(separator: "_")
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count > 100 {
            return String(trimmed.prefix(100))
        }
        return trimmed.isEmpty ? "song" : trimmed
    }

}
