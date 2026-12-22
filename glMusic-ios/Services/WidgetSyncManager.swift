//
//  WidgetSyncManager.swift
//  glMusic-ios
//

import Foundation
import SwiftData
import UIKit
import WidgetKit

@MainActor
final class WidgetSyncManager {
    static let shared = WidgetSyncManager()

    private weak var audioPlayer: AudioPlayerManager?
    private var modelContainer: ModelContainer?
    private var ncmService: NCMService?
    private var lastTimelineReloadAt: Date = .distantPast
    private var lastSyncedKey: String = ""
    private var lastLoadedUpNextSongIds: [Int] = []
    private var lastAnchorStart: Date?
    private var isObservingDarwin = false

    private init() {}

    func configure(
        audioPlayer: AudioPlayerManager,
        modelContainer: ModelContainer,
        ncmService: NCMService
    ) {
        self.audioPlayer = audioPlayer
        self.modelContainer = modelContainer
        self.ncmService = ncmService
        registerDarwinObserverIfNeeded()
        processPendingCommandIfAny()
        syncFromPlayer(forceReload: true)
    }

    func syncFromPlayer(coverImage: UIImage? = nil, forceReload: Bool = false) {
        guard let player = audioPlayer else { return }

        guard let song = player.currentSong else {
            let empty = WidgetPlaybackSnapshot.placeholder
            if empty != WidgetSharedStore.loadSnapshot() || forceReload {
                WidgetSharedStore.saveSnapshot(empty)
                reloadTimelines(force: true)
            }
            return
        }

        let coverFileName = "cover_\(song.id).jpg"
        if let coverImage {
            WidgetSharedStore.saveCoverImage(coverImage, fileName: coverFileName)
        } else if let localData = song.localArtworkData,
                  WidgetSharedStore.loadCoverImage(fileName: coverFileName) == nil,
                  let image = UIImage(data: localData) {
            WidgetSharedStore.saveCoverImage(image, fileName: coverFileName)
        }

        let upNextItems = buildUpNextItems(from: player)
        let previousItem = buildPreviousItem(from: player)
        let isLiked = checkIsFavorite(songId: song.id)
        let durationSeconds = player.duration > 0 ? player.duration : Double(song.durationMs) / 1000.0
        let now = Date()

        let snapshot = WidgetPlaybackSnapshot(
            songId: song.id,
            title: song.name,
            artist: song.artistsText,
            album: song.albumName,
            sourceLabel: player.currentPlaySourceLabel ?? "正在播放",
            isPlaying: player.isPlaying,
            isLiked: isLiked,
            progress: player.progress,
            currentTimeText: formatDuration(player.currentTime),
            durationText: formatDuration(durationSeconds),
            coverFileName: coverFileName,
            upNext: upNextItems,
            previous: previousItem,
            updatedAt: now,
            elapsedSeconds: player.currentTime,
            durationSeconds: durationSeconds
        )

        WidgetSharedStore.saveSnapshot(snapshot)

        let stateKey = "\(song.id)|\(player.isPlaying)|\(isLiked)|\(previousItem?.id ?? -1)|\(upNextItems.map(\.id))"
        let stateChanged = (stateKey != lastSyncedKey)
        lastSyncedKey = stateKey

        // Detect seeks: the playback anchor (now - currentTime) jumps while playing.
        var anchorMoved = false
        if player.isPlaying {
            let anchor = now.addingTimeInterval(-player.currentTime)
            if let last = lastAnchorStart, abs(anchor.timeIntervalSince(last)) > 6 {
                anchorMoved = true
            }
            lastAnchorStart = anchor
        } else {
            lastAnchorStart = nil
        }

        if stateChanged || forceReload || anchorMoved {
            reloadTimelines(force: true)
            cacheUpNextCoversIfNeeded(player: player, items: ([previousItem] + upNextItems).compactMap { $0 })
        }
        // No periodic reload while playing: the widget animates progress from
        // playbackInterval itself. Reloading every 15s exhausts the widget
        // refresh budget and the system stops honoring reloads (sync dies
        // until reinstall). Only state changes reload now.
    }

    func processPendingCommandIfAny() {
        guard let command = WidgetSharedStore.consumePendingCommand(),
              let player = audioPlayer else {
            return
        }

        switch command.action {
        case .togglePlayPause:
            if player.currentSong != nil {
                player.togglePlayPause()
            }
        case .nextTrack:
            player.playNext(using: ncmService)
        case .previousTrack:
            player.playPrevious(using: ncmService)
        case .toggleFavorite:
            if let song = player.currentSong {
                toggleFavorite(song: song)
            }
        case .playQueueIndex:
            if let index = command.queueIndex, player.queue.indices.contains(index) {
                player.playAt(index: index, using: ncmService)
            }
        }

        syncFromPlayer(forceReload: true)
    }

    // MARK: - Private Helpers

    private func buildUpNextItems(from player: AudioPlayerManager) -> [WidgetQueueItem] {
        return player.upcomingQueueIndices(limit: 4).map { idx in
            let track = player.queue[idx]
            return WidgetQueueItem(
                id: track.id,
                queueIndex: idx,
                name: track.name,
                artistsText: track.artistsText,
                durationText: formatDuration(Double(track.durationMs) / 1000.0),
                coverFileName: "cover_\(track.id).jpg",
                durationSeconds: Double(track.durationMs) / 1000.0,
                albumName: track.albumName
            )
        }
    }

    private func buildPreviousItem(from player: AudioPlayerManager) -> WidgetQueueItem? {
        guard let idx = player.previousQueueIndexForWidget(),
              player.queue.indices.contains(idx) else { return nil }
        let track = player.queue[idx]
        return WidgetQueueItem(
            id: track.id,
            queueIndex: idx,
            name: track.name,
            artistsText: track.artistsText,
            durationText: formatDuration(Double(track.durationMs) / 1000.0),
            coverFileName: "cover_\(track.id).jpg",
            durationSeconds: Double(track.durationMs) / 1000.0,
            albumName: track.albumName
        )
    }

    private func cacheUpNextCoversIfNeeded(player: AudioPlayerManager, items: [WidgetQueueItem]) {
        let ids = items.map(\.id)
        guard ids != lastLoadedUpNextSongIds else { return }
        lastLoadedUpNextSongIds = ids

        var activeFiles: Set<String> = []
        if let currentId = player.currentSong?.id {
            activeFiles.insert("cover_\(currentId).jpg")
        }
        for item in items {
            activeFiles.insert("cover_\(item.id).jpg")
        }
        WidgetSharedStore.pruneUnusedCovers(keeping: activeFiles)

        let tracksToFetch = items.compactMap { item -> (Int, NCMSong)? in
            guard player.queue.indices.contains(item.queueIndex) else { return nil }
            let song = player.queue[item.queueIndex]
            let fileName = "cover_\(song.id).jpg"
            if WidgetSharedStore.loadCoverImage(fileName: fileName) != nil {
                return nil
            }
            return (song.id, song)
        }

        guard !tracksToFetch.isEmpty else { return }

        Task {
            for (songId, song) in tracksToFetch {
                let fileName = "cover_\(songId).jpg"
                if let localData = song.localArtworkData, let image = UIImage(data: localData) {
                    WidgetSharedStore.saveCoverImage(image, fileName: fileName)
                } else if let url = song.coverURL,
                          let (data, _) = try? await URLSession.shared.data(from: url),
                          let image = UIImage(data: data) {
                    WidgetSharedStore.saveCoverImage(image, fileName: fileName)
                }
            }
            // No reload for covers: they appear on the next state reload or
            // precomputed timeline entry. Reloading here burned budget.
        }
    }

    private func checkIsFavorite(songId: Int) -> Bool {
        guard let container = modelContainer else { return false }
        let context = container.mainContext
        let descriptor = FetchDescriptor<CustomPlaylist>(
            predicate: #Predicate<CustomPlaylist> { $0.isFavorites }
        )
        guard let fav = try? context.fetch(descriptor).first else { return false }
        return fav.songs.contains { $0.songId == songId }
    }

    private func toggleFavorite(song: NCMSong) {
        guard let container = modelContainer else { return }
        let context = container.mainContext
        let fav = LibraryDefaults.ensureFavoritesPlaylist(in: context)
        if let existing = fav.songs.first(where: { $0.songId == song.id }) {
            fav.songs.removeAll { $0.id == existing.id }
            context.delete(existing)
        } else {
            let saved = SavedPlaylistSong(song: song, orderIndex: fav.songs.count, playlist: fav)
            fav.songs.append(saved)
        }
        try? context.save()
    }

    // Reload budget discipline (2026-12-21): the system grants roughly
    // 40-70 timeline reloads a day. One song used to trigger up to 4
    // (track change, play start, current cover, up-next covers), so an
    // evening of listening exhausted it and the widget froze on the
    // placeholder. Now: natural song changes are covered by precomputed
    // timeline entries in the widget, cover caching never reloads, and
    // manual/state reloads are coalesced to at most one per 5 seconds.
    private var reloadCount = 0
    private var pendingReloadTask: Task<Void, Never>?

    private func reloadTimelines(force: Bool, reason: String = "state") {
        let now = Date()
        let sinceLast = now.timeIntervalSince(lastTimelineReloadAt)
        if sinceLast >= 5 {
            performReload(reason: reason)
            return
        }
        // Coalesce bursts (track change + play start + cover) into one.
        pendingReloadTask?.cancel()
        let delay = 5 - sinceLast
        pendingReloadTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.performReload(reason: reason + "+coalesced")
        }
    }

    private func performReload(reason: String) {
        lastTimelineReloadAt = Date()
        reloadCount += 1
        print("[WidgetReload] #\(reloadCount) reason=\(reason)")
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func registerDarwinObserverIfNeeded() {
        guard !isObservingDarwin else { return }
        isObservingDarwin = true
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let name = WidgetConstants.commandDarwinNotification as CFString
        CFNotificationCenterAddObserver(
            center,
            Unmanaged.passUnretained(self).toOpaque(),
            { _, _, _, _, _ in
                Task { @MainActor in
                    WidgetSyncManager.shared.processPendingCommandIfAny()
                }
            },
            name,
            nil,
            .deliverImmediately
        )
    }
}
