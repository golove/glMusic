//
//  DownloadedSong.swift
//  glMusic
//
//  Created by go love on 10/29/26.
//

import Foundation
import SwiftUI

// MARK: - Downloaded Song Model

struct DownloadedSong: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let artist: String
    let album: String
    let coverUrl: String?
    let durationMs: Int
    let fileName: String
    let localCoverName: String?
    let localLyricName: String?
    var fileSize: Int64
    let downloadedAt: Date
    var isLocalImport: Bool? = false

    var isLocal: Bool {
        isLocalImport == true || id < 0
    }

    var sourceBadgeText: String {
        isLocal ? "本地" : "已下载"
    }

    var displayArtist: String { artist }
    var displayAlbum: String { album }
    var durationText: String {
        let totalSeconds = durationMs / 1000
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    var fileSizeText: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    /// 转换为 APISong 供 PlayerManager 直接无缝播放
    var asAPISong: APISong {
        APISong(
            id: id,
            name: name,
            artists: [APIArtistBrief(id: 0, name: artist, picUrl: nil)],
            album: APIAlbumBrief(id: 0, name: album, picUrl: coverUrl),
            duration: durationMs
        )
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: DownloadedSong, rhs: DownloadedSong) -> Bool { lhs.id == rhs.id }
}

// MARK: - Download Status

enum DownloadStatus: Equatable {
    case notDownloaded
    case waiting
    case downloading(progress: Double)
    case downloaded
    case failed(error: String)
}

