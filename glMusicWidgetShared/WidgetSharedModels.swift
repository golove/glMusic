//
//  WidgetSharedModels.swift
//  glMusic-ios
//

import Foundation
import UIKit

enum WidgetConstants {
    static let appGroupID = "group.com.golove.glMusic-ios"
    static let snapshotKey = "widget_playback_snapshot_v1"
    static let pendingCommandKey = "widget_pending_command_v1"
    static let commandDarwinNotification = "com.golove.glMusic-ios.widgetCommand"
    static let coversDirectoryName = "WidgetCovers"
}

struct WidgetQueueItem: Codable, Hashable, Sendable, Identifiable {
    let id: Int
    let queueIndex: Int
    let name: String
    let artistsText: String
    let durationText: String
    let coverFileName: String?
    // For precomputed timeline entries (2026-12-21): the widget schedules
    // up-next songs at their estimated start times so a natural song change
    // needs no timeline reload at all.
    var durationSeconds: Double? = nil
    var albumName: String? = nil
}

struct WidgetPlaybackSnapshot: Codable, Equatable, Sendable {
    var songId: Int?
    var title: String
    var artist: String
    var album: String
    var sourceLabel: String?
    var isPlaying: Bool
    var isLiked: Bool
    var progress: Double
    var currentTimeText: String
    var durationText: String
    var coverFileName: String?
    var upNext: [WidgetQueueItem]
    var previous: WidgetQueueItem? = nil
    var updatedAt: Date
    var elapsedSeconds: Double? = nil
    var durationSeconds: Double? = nil

    /// Live playback window for system-animated progress (nil when paused/unknown/ended).
    var playbackInterval: ClosedRange<Date>? {
        guard isPlaying,
              let duration = durationSeconds, duration.isFinite, duration > 0 else { return nil }
        let elapsed = max(0, min(elapsedSeconds ?? 0, duration))
        let start = updatedAt.addingTimeInterval(-elapsed)
        let end = start.addingTimeInterval(duration)
        guard end > Date.now else { return nil }
        return start...end
    }

    static let placeholder = WidgetPlaybackSnapshot(
        songId: nil,
        title: "glMusic",
        artist: "轻点开始播放音乐",
        album: "",
        sourceLabel: "正在播放",
        isPlaying: false,
        isLiked: false,
        progress: 0,
        currentTimeText: "00:00",
        durationText: "00:00",
        coverFileName: nil,
        upNext: [],
        updatedAt: .now,
        elapsedSeconds: nil,
        durationSeconds: nil
    )
}

enum WidgetCommandAction: String, Codable, Sendable {
    case togglePlayPause
    case nextTrack
    case previousTrack
    case toggleFavorite
    case playQueueIndex
}

struct WidgetPendingCommand: Codable, Sendable {
    let id: UUID
    let action: WidgetCommandAction
    let queueIndex: Int?
    let createdAt: Date

    init(action: WidgetCommandAction, queueIndex: Int? = nil) {
        self.id = UUID()
        self.action = action
        self.queueIndex = queueIndex
        self.createdAt = .now
    }
}

enum WidgetSharedStore {
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: WidgetConstants.appGroupID) ?? .standard
    }

    static var coversDirectoryURL: URL? {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: WidgetConstants.appGroupID
        ) else {
            return nil
        }
        let dir = container.appendingPathComponent(WidgetConstants.coversDirectoryName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    // Snapshot lives in a file inside the App Group container, not in the
    // shared UserDefaults suite: cfprefsd caches suite values per process,
    // so the widget kept reading a stale placeholder while the app wrote
    // new songs (2026-12-20). A plain file read is always fresh.
    private static var snapshotFileURL: URL? {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: WidgetConstants.appGroupID
        )?.appendingPathComponent("widget_snapshot.json")
    }

    static func loadSnapshot() -> WidgetPlaybackSnapshot {
        if let url = snapshotFileURL,
           let data = try? Data(contentsOf: url),
           let snapshot = try? JSONDecoder().decode(WidgetPlaybackSnapshot.self, from: data) {
            return snapshot
        }
        guard let data = defaults.data(forKey: WidgetConstants.snapshotKey),
              let snapshot = try? JSONDecoder().decode(WidgetPlaybackSnapshot.self, from: data) else {
            return .placeholder
        }
        return snapshot
    }

    static func saveSnapshot(_ snapshot: WidgetPlaybackSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        if let url = snapshotFileURL {
            try? data.write(to: url, options: .atomic)
        }
        defaults.set(data, forKey: WidgetConstants.snapshotKey)
    }

    static func enqueueCommand(_ command: WidgetPendingCommand) {
        guard let data = try? JSONEncoder().encode(command) else { return }
        defaults.set(data, forKey: WidgetConstants.pendingCommandKey)
        postDarwinNotification()
    }

    static func consumePendingCommand() -> WidgetPendingCommand? {
        guard let data = defaults.data(forKey: WidgetConstants.pendingCommandKey),
              let command = try? JSONDecoder().decode(WidgetPendingCommand.self, from: data) else {
            return nil
        }
        defaults.removeObject(forKey: WidgetConstants.pendingCommandKey)
        return command
    }

    static func saveCoverImage(_ image: UIImage, fileName: String) {
        guard let dir = coversDirectoryURL else { return }
        let targetURL = dir.appendingPathComponent(fileName)
        let maxDimension: CGFloat = 420
        let resized = downsampledImage(image, maxDimension: maxDimension)
        guard let jpegData = resized.jpegData(compressionQuality: 0.82) else { return }
        try? jpegData.write(to: targetURL, options: .atomic)
    }

    static func loadCoverImage(fileName: String?) -> UIImage? {
        guard let fileName, !fileName.isEmpty,
              let dir = coversDirectoryURL else {
            return nil
        }
        let url = dir.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func pruneUnusedCovers(keeping activeFileNames: Set<String>) {
        guard let dir = coversDirectoryURL,
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return
        }
        for fileURL in files where !activeFileNames.contains(fileURL.lastPathComponent) {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    private static func downsampledImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let maxSide = max(size.width, size.height)
        guard maxSide > maxDimension, maxSide > 0 else { return image }
        let scale = maxDimension / maxSide
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    private static func postDarwinNotification() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let name = CFNotificationName(WidgetConstants.commandDarwinNotification as CFString)
        CFNotificationCenterPostNotification(center, name, nil, nil, true)
    }
}
