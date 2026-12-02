//
//  DownloadManager+Import.swift
//  glMusic
//
//  Created by go love on 10/29/26.
//

import Foundation
import SwiftUI
import AppKit
import AVFoundation
import UniformTypeIdentifiers

extension DownloadManager {
    // MARK: - Local Song Import (本地音乐导入)

    /// 弹出系统原生文件/目录选择器导入本地音频
    @MainActor
    func openFilePickerToImport() {
        let panel = NSOpenPanel()
        panel.title = "选择本地音频文件或文件夹"
        panel.message = "支持导入 MP3、FLAC、M4A、WAV、AAC、AIFF、ALAC、OGG 等音频格式"
        panel.prompt = "导入"
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [
            .audio,
            .mp3,
            UTType(filenameExtension: "flac") ?? .audio,
            UTType(filenameExtension: "m4a") ?? .audio,
            UTType(filenameExtension: "wav") ?? .audio,
            UTType(filenameExtension: "aac") ?? .audio,
            UTType(filenameExtension: "aiff") ?? .audio,
            UTType(filenameExtension: "ogg") ?? .audio
        ]

        panel.begin { [weak self] response in
            guard response == .OK else { return }
            let urls = panel.urls
            guard !urls.isEmpty else { return }
            Task { @MainActor [weak self] in
                await self?.importLocalSongs(from: urls)
            }
        }
    }

    // MARK: - Main Import Logic

    @discardableResult
    func importLocalSongs(from urls: [URL]) async -> (imported: Int, skipped: Int, failed: Int) {
        let audioFiles = collectAudioFiles(from: urls)
        guard !audioFiles.isEmpty else {
            importStatusMessage = "未发现支持的音频文件"
            Task {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                self.importStatusMessage = nil
            }
            return (0, 0, 0)
        }

        isImporting = true
        var importedCount = 0
        var skippedCount = 0
        var failedCount = 0
        var newlyImported: [DownloadedSong] = []

        for (index, fileURL) in audioFiles.enumerated() {
            importStatusMessage = "正在导入 (\(index + 1)/\(audioFiles.count)): \(fileURL.lastPathComponent)"
            let metadata = await extractMetadata(from: fileURL)
            let result = processSingleAudioImport(fileURL: fileURL, metadata: metadata)
            switch result {
            case .skipped:
                skippedCount += 1
            case .imported(let song):
                newlyImported.append(song)
                importedCount += 1
            case .failed:
                failedCount += 1
            }
        }

        commitImportedSongs(newlyImported)
        isImporting = false
        finalizeImportStatus(importedCount: importedCount, skippedCount: skippedCount)
        return (importedCount, skippedCount, failedCount)
    }

    private enum SingleImportResult {
        case skipped
        case imported(DownloadedSong)
        case failed
    }

    private func processSingleAudioImport(fileURL: URL, metadata: LocalAudioMetadata) -> SingleImportResult {
        let safeTitle = sanitizeFileName(metadata.title)
        let safeArtist = sanitizeFileName(metadata.artist)
        let ext = fileURL.pathExtension.isEmpty ? "mp3" : fileURL.pathExtension.lowercased()

        let baseIdentifier = "\(fileURL.lastPathComponent)_\(metadata.durationMs)"
        var songId = generateLocalSongId(for: baseIdentifier)
        let candidateFileName = "local_\(abs(songId))_\(safeTitle) - \(safeArtist).\(ext)"

        if isDuplicateLocalSong(candidateFileName: candidateFileName, metadata: metadata) {
            return .skipped
        }

        while downloadedSongIds.contains(songId) &&
              downloadedSongs.first(where: { $0.id == songId })?.fileName != candidateFileName {
            songId -= 1
        }

        let audioFileName = "local_\(abs(songId))_\(safeTitle) - \(safeArtist).\(ext)"
        let targetAudioURL = downloadsDirectory.appendingPathComponent(audioFileName)

        do {
            try copyFileIfNeeded(from: fileURL, to: targetAudioURL)
            let (coverFileName, coverURLString) = saveCoverData(metadata.artworkData, songId: songId)
            let lyricFileName = saveCompanionLyric(metadata.lyricText, songId: songId, safeTitle: safeTitle)

            let attrs = try? FileManager.default.attributesOfItem(atPath: targetAudioURL.path)
            let fileSize = (attrs?[.size] as? Int64) ?? 0

            let downloadedSong = DownloadedSong(
                id: songId,
                name: metadata.title,
                artist: metadata.artist,
                album: metadata.album,
                coverUrl: coverURLString,
                durationMs: metadata.durationMs,
                fileName: audioFileName,
                localCoverName: coverFileName,
                localLyricName: lyricFileName,
                fileSize: fileSize,
                downloadedAt: Date(),
                isLocalImport: true
            )
            return .imported(downloadedSong)
        } catch {
            print("❌ 导入本地音频失败 (\(fileURL.lastPathComponent)): \(error)")
            return .failed
        }
    }

    // MARK: - Import Helpers

    private func isDuplicateLocalSong(candidateFileName: String, metadata: LocalAudioMetadata) -> Bool {
        downloadedSongs.contains { song in
            song.fileName == candidateFileName ||
            (song.name == metadata.title &&
             song.artist == metadata.artist &&
             abs(song.durationMs - metadata.durationMs) < 1000)
        }
    }

    private func copyFileIfNeeded(from source: URL, to destination: URL) throws {
        if source.standardizedFileURL != destination.standardizedFileURL {
            if FileManager.default.fileExists(atPath: destination.path) {
                try? FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: source, to: destination)
        }
    }

    private func saveCoverData(_ data: Data?, songId: Int) -> (String?, String?) {
        guard let artworkData = data else { return (nil, nil) }
        let coverFileName = "local_\(abs(songId))_cover.jpg"
        let targetCoverURL = downloadsDirectory.appendingPathComponent(coverFileName)
        try? artworkData.write(to: targetCoverURL)
        return (coverFileName, targetCoverURL.absoluteString)
    }

    private func saveCompanionLyric(_ lyricText: String?, songId: Int, safeTitle: String) -> String? {
        guard let lyric = lyricText, !lyric.isEmpty else { return nil }
        let lyricFileName = "local_\(abs(songId))_\(safeTitle).lrc"
        let targetLyricURL = downloadsDirectory.appendingPathComponent(lyricFileName)
        try? lyric.write(to: targetLyricURL, atomically: true, encoding: .utf8)
        return lyricFileName
    }

    private func commitImportedSongs(_ newlyImported: [DownloadedSong]) {
        guard !newlyImported.isEmpty else { return }
        for song in newlyImported {
            downloadedSongs.removeAll(where: { $0.id == song.id || $0.fileName == song.fileName })
            downloadedSongs.insert(song, at: 0)
            downloadedSongIds.insert(song.id)
        }
        saveMetadata()
    }

    private func finalizeImportStatus(importedCount: Int, skippedCount: Int) {
        if importedCount > 0 {
            var message = "成功导入 \(importedCount) 首本地歌曲"
            if skippedCount > 0 {
                message += "（跳过 \(skippedCount) 首已存在）"
            }
            importStatusMessage = message
        } else if skippedCount > 0 {
            importStatusMessage = "所选歌曲均已导入（跳过 \(skippedCount) 首）"
        } else {
            importStatusMessage = "未成功导入歌曲"
        }

        Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            self.importStatusMessage = nil
        }
    }

    // MARK: - File Discovery & ID Generation

    func collectAudioFiles(from urls: [URL]) -> [URL] {
        let supportedExtensions: Set<String> = [
            "mp3", "m4a", "flac", "wav", "aac", "aiff", "aif", "alac", "ogg"
        ]
        var result: [URL] = []
        let fileManager = FileManager.default

        for url in urls {
            var isDirectory: ObjCBool = false
            if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) {
                if isDirectory.boolValue {
                    if let enumerator = fileManager.enumerator(
                        at: url,
                        includingPropertiesForKeys: [.isRegularFileKey],
                        options: [.skipsHiddenFiles, .skipsPackageDescendants]
                    ) {
                        for case let fileURL as URL in enumerator {
                            if supportedExtensions.contains(fileURL.pathExtension.lowercased()) {
                                result.append(fileURL)
                            }
                        }
                    }
                } else if supportedExtensions.contains(url.pathExtension.lowercased()) {
                    result.append(url)
                }
            }
        }
        return result
    }

    func generateLocalSongId(for filename: String) -> Int {
        var hasherValue: UInt64 = 5381
        for byte in filename.utf8 {
            hasherValue = ((hasherValue << 5) &+ hasherValue) &+ UInt64(byte)
        }
        let positive = Int(hasherValue & 0x7FFFFFFF)
        let safePositive = positive == 0 ? 1 : positive
        return -safePositive
    }
}
