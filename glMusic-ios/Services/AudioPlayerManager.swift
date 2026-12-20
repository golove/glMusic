//
//  AudioPlayerManager.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import AVFoundation
import Combine
import Foundation
import MediaPlayer
import NeteaseCloudMusicAPI
import Observation
import UIKit

@MainActor
protocol SongPlayURLProviding: AnyObject {
    func fetchSongPlayInfo(
        id: Int,
        level: SoundQualityType?,
        songTitle: String?,
        artistName: String?,
        durationSeconds: Int
    ) async throws -> SongPlayInfo?
    func invalidateCachedPlayURL(for songId: Int)
}

extension SongPlayURLProviding {
    func invalidateCachedPlayURL(for songId: Int) {}
}

extension NCMService: SongPlayURLProviding {}

enum PlaybackMode: String, CaseIterable, Identifiable, Sendable {
    case repeatAll
    case repeatOne
    case shuffle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .repeatAll: return "列表循环"
        case .repeatOne: return "单曲循环"
        case .shuffle: return "随机播放"
        }
    }

    var systemImage: String {
        switch self {
        case .repeatAll: return "repeat"
        case .repeatOne: return "repeat.1"
        case .shuffle: return "shuffle"
        }
    }

    var next: PlaybackMode {
        switch self {
        case .repeatAll: return .repeatOne
        case .repeatOne: return .shuffle
        case .shuffle: return .repeatAll
        }
    }
}

@MainActor
@Observable
final class AudioPlayerManager {
    private static let modeStorageKey = "glmusic_playback_mode"

    private(set) var currentSong: NCMSong?
    private(set) var queue: [NCMSong] = [] {
        didSet {
            refreshUpcomingShuffleIndex(reset: true)
        }
    }
    private(set) var currentIndex: Int? {
        didSet {
            refreshUpcomingShuffleIndex()
        }
    }
    private(set) var isPlaying: Bool = false
    private(set) var isLoading: Bool = false
    private(set) var isBuffering: Bool = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var currentPlaySourceLabel: String?
    private(set) var isPlayingTrial: Bool = false
    var statusMessage: String?

    var playbackMode: PlaybackMode {
        didSet {
            UserDefaults.standard.set(playbackMode.rawValue, forKey: Self.modeStorageKey)
            refreshUpcomingShuffleIndex(reset: true)
        }
    }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(max(currentTime / duration, 0), 1)
    }

    var canGoPrevious: Bool {
        guard !queue.isEmpty, let idx = currentIndex else { return false }
        if playbackMode == .shuffle {
            return !shuffleHistory.isEmpty || queue.count > 1
        }
        if playbackMode == .repeatAll && queue.count > 1 {
            return true
        }
        return idx > 0
    }

    var canGoNext: Bool {
        guard !queue.isEmpty, let idx = currentIndex else { return false }
        if queue.count > 1 && (playbackMode == .repeatAll || playbackMode == .shuffle) {
            return true
        }
        return idx + 1 < queue.count
    }

    var previousSong: NCMSong? {
        guard let idx = previousSongIndex(), queue.indices.contains(idx) else { return nil }
        return queue[idx]
    }

    var nextSong: NCMSong? {
        guard let idx = nextSongIndex(), queue.indices.contains(idx) else { return nil }
        return queue[idx]
    }

    private var player: AVPlayer = AudioPlayerManager.makePlayer()

    private static func makePlayer() -> AVPlayer {
        let p = AVPlayer()
        p.automaticallyWaitsToMinimizeStalling = true
        return p
    }

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failedToEndObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var resumptionObserver: NSObjectProtocol?
    private var routeChangeObserver: NSObjectProtocol?
    private var mediaServicesResetObserver: NSObjectProtocol?
    private var timeControlObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?

    private var loadTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var isSeeking = false
    private var seekGeneration = 0
    private var cachedArtworkSongId: Int?
    private var cachedMPArtwork: MPMediaItemArtwork?

    private var shuffleHistory: [Int] = []
    /// Persistent shuffle lookahead plan; `first` is the next track to play.
    private var shuffleUpcoming: [Int] = []
    private var shuffleAnchorIndex: Int?
    private var upcomingShuffleIndex: Int? { shuffleUpcoming.first }
    private static let shuffleLookahead = 5
    private var wasPlayingBeforeInterruption = false
    private var audioSessionConfigured = false
    private var currentPlaySourceIsLocal = false
    private var currentPlayInfoIsUnblocked = false
    private var currentPlayURL: URL?
    private var fallbackRetrySongId: Int?
    private weak var activeService: (any SongPlayURLProviding)?
    private let enableSystemMediaIntegration: Bool
    var localFileLookup: ((Int) -> URL?)?

    init(enableSystemMediaIntegration: Bool = true) {
        self.enableSystemMediaIntegration = enableSystemMediaIntegration
        if let raw = UserDefaults.standard.string(forKey: Self.modeStorageKey),
           let mode = PlaybackMode(rawValue: raw) {
            self.playbackMode = mode
        } else {
            self.playbackMode = .repeatAll
        }

        setupPlayerObservers()
        if enableSystemMediaIntegration {
            setupAudioSessionNotifications()
            setupRemoteCommands()
        }
    }

    // MARK: - Playback Actions

    func play(song: NCMSong, in newQueue: [NCMSong]? = nil, using service: any SongPlayURLProviding) {
        activeService = service

        if let newQueue, !newQueue.isEmpty {
            queue = newQueue
            if let idx = queue.firstIndex(where: { $0.id == song.id }) {
                if currentIndex == idx && currentSong?.id == song.id && player.currentItem != nil {
                    togglePlayPause()
                    return
                }
                startPlayback(at: idx, using: service)
                return
            }
        }

        if let existingIdx = queue.firstIndex(where: { $0.id == song.id }) {
            if currentIndex == existingIdx && currentSong?.id == song.id && player.currentItem != nil {
                togglePlayPause()
                return
            }
            startPlayback(at: existingIdx, using: service)
            return
        }

        queue = [song]
        shuffleHistory.removeAll()
        startPlayback(at: 0, using: service)
    }

    func playAll(_ songs: [NCMSong], startingAt index: Int = 0, using service: any SongPlayURLProviding) {
        guard !songs.isEmpty else { return }
        activeService = service
        queue = songs
        shuffleHistory.removeAll()
        let safeIndex = min(max(index, 0), songs.count - 1)
        startPlayback(at: safeIndex, using: service)
    }

    func playAt(index: Int, using service: (any SongPlayURLProviding)? = nil) {
        guard queue.indices.contains(index) else { return }
        let resolvedService = service ?? activeService
        if let resolvedService {
            activeService = resolvedService
        }
        if let currentIndex, currentIndex == index, player.currentItem != nil {
            togglePlayPause()
            return
        }
        if let currentIndex {
            shuffleHistory.append(currentIndex)
        }
        guard let svc = resolvedService else { return }
        startPlayback(at: index, using: svc)
    }

    func insertNext(_ song: NCMSong, using service: any SongPlayURLProviding) {
        activeService = service
        guard !queue.isEmpty, let currentIdx = currentIndex else {
            play(song: song, in: [song], using: service)
            return
        }

        if currentSong?.id == song.id {
            return
        }

        if let existingIdx = queue.firstIndex(where: { $0.id == song.id }) {
            queue.remove(at: existingIdx)
            let adjustedCurrent = existingIdx < currentIdx ? currentIdx - 1 : currentIdx
            currentIndex = adjustedCurrent
            let targetIdx = min(adjustedCurrent + 1, queue.count)
            queue.insert(song, at: targetIdx)
        } else {
            let targetIdx = min(currentIdx + 1, queue.count)
            queue.insert(song, at: targetIdx)
        }
    }

    func removeFromQueue(at index: Int) {
        guard queue.indices.contains(index) else { return }
        let wasCurrent = (currentIndex == index)
        queue.remove(at: index)
        shuffleHistory = shuffleHistory.compactMap { histIdx in
            if histIdx == index { return nil }
            return histIdx > index ? histIdx - 1 : histIdx
        }

        guard !queue.isEmpty else {
            stop()
            return
        }

        if wasCurrent {
            let nextIdx = min(index, queue.count - 1)
            if let svc = activeService {
                startPlayback(at: nextIdx, using: svc)
            } else {
                currentIndex = nextIdx
                currentSong = queue[nextIdx]
            }
        } else if let currentIdx = currentIndex, index < currentIdx {
            currentIndex = currentIdx - 1
        }
    }

    func moveInQueue(from source: IndexSet, to destination: Int) {
        guard !source.isEmpty else { return }
        let currentSongId = currentIndex.flatMap { queue.indices.contains($0) ? queue[$0].id : nil }
        var updated = queue
        let movingItems = source.sorted().map { updated[$0] }
        for idx in source.sorted(by: >) {
            updated.remove(at: idx)
        }
        let adjustedDest = destination - source.filter { $0 < destination }.count
        let clampedDest = min(max(0, adjustedDest), updated.count)
        updated.insert(contentsOf: movingItems, at: clampedDest)
        queue = updated
        if let currentSongId {
            currentIndex = queue.firstIndex(where: { $0.id == currentSongId })
        }
    }

    func clearQueueExceptCurrent() {
        guard let current = currentSong else {
            stop()
            return
        }
        queue = [current]
        currentIndex = 0
        shuffleHistory.removeAll()
    }

    func togglePlayPause() {
        guard player.currentItem != nil else {
            if let currentIndex, let svc = activeService {
                startPlayback(at: currentIndex, using: svc)
            }
            return
        }
        if isPlaying {
            player.pause()
            isPlaying = false
            isBuffering = false
        } else {
            try? activateAudioSessionIfNeeded()
            player.play()
            isPlaying = true
        }
        updateNowPlayingInfo()
    }

    func cyclePlaybackMode() {
        playbackMode = playbackMode.next
    }

    private func refreshUpcomingShuffleIndex(reset: Bool = false) {
        guard playbackMode == .shuffle,
              queue.count > 1,
              let idx = currentIndex,
              queue.indices.contains(idx)
        else {
            shuffleUpcoming = []
            shuffleAnchorIndex = nil
            return
        }

        var plan = shuffleUpcoming
        if reset {
            plan = []
        } else if idx == shuffleAnchorIndex {
            // unchanged; keep plan
        } else if idx == plan.first {
            plan.removeFirst()
        } else {
            plan = []
        }
        shuffleAnchorIndex = idx

        plan.removeAll { !queue.indices.contains($0) || $0 == idx }
        while plan.count < Self.shuffleLookahead {
            let fresh = queue.indices.filter { $0 != idx && !plan.contains($0) }
            let fallback = queue.indices.filter { $0 != idx && $0 != plan.last }
            guard let pick = fresh.randomElement() ?? fallback.randomElement() else { break }
            plan.append(pick)
        }
        shuffleUpcoming = plan
    }

    /// Queue indices expected to play after the current track, in order (for previews such as the widget).
    func upcomingQueueIndices(limit: Int) -> [Int] {
        guard limit > 0, !queue.isEmpty, let idx = currentIndex, queue.indices.contains(idx) else { return [] }
        let count = queue.count
        switch playbackMode {
        case .repeatAll:
            return Array((1..<count).map { (idx + $0) % count }.prefix(limit))
        case .repeatOne:
            return Array((idx + 1)..<min(idx + 1 + limit, count))
        case .shuffle:
            var seen: Set<Int> = []
            let ordered = shuffleUpcoming.filter { queue.indices.contains($0) && $0 != idx && seen.insert($0).inserted }
            return Array(ordered.prefix(limit))
        }
    }

    /// Queue index the previous-track action would jump to (for previews such as the widget).
    func previousQueueIndexForWidget() -> Int? {
        guard !queue.isEmpty, let idx = currentIndex, queue.indices.contains(idx) else { return nil }
        if playbackMode == .shuffle {
            if let lastHist = shuffleHistory.last, queue.indices.contains(lastHist), lastHist != idx {
                return lastHist
            }
            return queue.count > 1 ? (idx - 1 + queue.count) % queue.count : nil
        }
        if idx > 0 { return idx - 1 }
        if playbackMode == .repeatAll && queue.count > 1 { return queue.count - 1 }
        return nil
    }

    private func nextSongIndex() -> Int? {
        guard !queue.isEmpty, let idx = currentIndex else { return nil }
        switch playbackMode {
        case .repeatAll:
            return idx + 1 < queue.count ? idx + 1 : (queue.count > 1 ? 0 : nil)
        case .repeatOne:
            return idx + 1 < queue.count ? idx + 1 : nil
        case .shuffle:
            guard queue.count > 1 else { return nil }
            if let upcomingShuffleIndex, queue.indices.contains(upcomingShuffleIndex), upcomingShuffleIndex != idx {
                return upcomingShuffleIndex
            }
            return (idx + 1) % queue.count
        }
    }

    private func previousSongIndex() -> Int? {
        guard !queue.isEmpty, let idx = currentIndex else { return nil }
        if playbackMode == .shuffle {
            if let lastHist = shuffleHistory.last, queue.indices.contains(lastHist), lastHist != idx {
                return lastHist
            }
            if queue.count > 1 {
                return (idx - 1 + queue.count) % queue.count
            }
            return nil
        }
        if idx > 0 {
            return idx - 1
        }
        if playbackMode == .repeatAll && queue.count > 1 {
            return queue.count - 1
        }
        return nil
    }

    func playNext(using service: (any SongPlayURLProviding)? = nil) {
        let svc = service ?? activeService
        guard !queue.isEmpty, let idx = currentIndex else { return }

        let nextIdx: Int?
        switch playbackMode {
        case .repeatAll, .repeatOne:
            if idx + 1 < queue.count {
                nextIdx = idx + 1
            } else if queue.count > 1 && playbackMode == .repeatAll {
                nextIdx = 0
            } else if playbackMode == .repeatOne {
                nextIdx = idx
            } else {
                nextIdx = nil
            }
        case .shuffle:
            if queue.count == 1 {
                nextIdx = 0
            } else if let upcoming = upcomingShuffleIndex,
                      queue.indices.contains(upcoming),
                      upcoming != idx {
                nextIdx = upcoming
            } else {
                let candidates = queue.indices.filter { $0 != idx }
                nextIdx = candidates.randomElement()
            }
        }

        guard let targetIdx = nextIdx else { return }
        if targetIdx != idx {
            shuffleHistory.append(idx)
            if shuffleHistory.count > 50 {
                shuffleHistory.removeFirst()
            }
        }

        if let svc {
            startPlayback(at: targetIdx, using: svc)
        } else {
            currentIndex = targetIdx
            currentSong = queue[targetIdx]
        }
    }

    func playPrevious(using service: (any SongPlayURLProviding)? = nil, restartIfPastThreshold: Bool = true) {
        let svc = service ?? activeService
        guard !queue.isEmpty, let idx = currentIndex else { return }

        if restartIfPastThreshold && currentTime > 4.0 && player.currentItem != nil {
            seek(to: 0)
            return
        }

        let prevIdx: Int?
        if playbackMode == .shuffle {
            if let lastHist = shuffleHistory.popLast(), queue.indices.contains(lastHist), lastHist != idx {
                prevIdx = lastHist
            } else if queue.count > 1 {
                prevIdx = (idx - 1 + queue.count) % queue.count
            } else {
                prevIdx = 0
            }
        } else if idx > 0 {
            prevIdx = idx - 1
        } else if playbackMode == .repeatAll && queue.count > 1 {
            prevIdx = queue.count - 1
        } else {
            prevIdx = nil
        }

        guard let targetIdx = prevIdx else { return }
        if let svc {
            startPlayback(at: targetIdx, using: svc)
        } else {
            currentIndex = targetIdx
            currentSong = queue[targetIdx]
        }
    }

    func seek(to fraction: Double) {
        guard player.currentItem != nil, duration > 0 else { return }
        let clamped = min(max(fraction, 0), 1)
        let targetSeconds = duration * clamped
        seek(toSeconds: targetSeconds)
    }

    func seek(toSeconds targetSeconds: TimeInterval) {
        guard player.currentItem != nil else { return }
        let upper = duration > 0 ? duration : targetSeconds
        let clampedSeconds = min(max(targetSeconds, 0), upper)
        let time = CMTime(seconds: clampedSeconds, preferredTimescale: 600)
        seekGeneration &+= 1
        let currentGen = seekGeneration
        isSeeking = true
        currentTime = clampedSeconds
        updateNowPlayingInfo()

        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            Task { @MainActor [weak self] in
                guard let self, self.seekGeneration == currentGen else { return }
                self.isSeeking = false
                if finished {
                    let actual = self.player.currentTime().seconds
                    if actual.isFinite && actual >= 0 {
                        self.currentTime = actual
                    }
                }
                self.updateNowPlayingInfo()
            }
        }
    }

    func retryCurrentSong(using service: (any SongPlayURLProviding)? = nil) {
        guard let currentIndex else { return }
        let svc = service ?? activeService
        if let svc {
            activeService = svc
            startPlayback(at: currentIndex, using: svc)
        }
    }

    func playUnblockedURL(_ url: URL, for songId: Int, title: String, sourceLabel: String) {
        loadTask?.cancel()
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        removeItemNotifications()
        player.pause()

        if currentSong?.id != songId {
            let synthetic = NCMSong(id: songId, name: title, artistsText: sourceLabel, albumName: "")
            queue = [synthetic]
            currentIndex = 0
            currentSong = synthetic
        }

        isLoading = false
        isBuffering = false
        isSeeking = false
        seekGeneration &+= 1
        currentTime = 0
        currentPlaySourceLabel = "音源匹配 · \(sourceLabel)"
        isPlayingTrial = false
        statusMessage = nil

        if enableSystemMediaIntegration {
            try? activateAudioSessionIfNeeded()
        }
        let item = makePlayerItem(for: url)
        attachItemObservers(to: item)
        player.replaceCurrentItem(with: item)
        player.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func stop() {
        loadTask?.cancel()
        artworkTask?.cancel()
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        removeItemNotifications()
        player.pause()
        player.replaceCurrentItem(with: nil)

        currentSong = nil
        currentIndex = nil
        queue = []
        shuffleHistory = []
        isPlaying = false
        isLoading = false
        isBuffering = false
        isSeeking = false
        seekGeneration &+= 1
        currentTime = 0
        duration = 0
        currentPlaySourceLabel = nil
        isPlayingTrial = false
        statusMessage = nil

        if enableSystemMediaIntegration {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            WidgetSyncManager.shared.syncFromPlayer(forceReload: true)
        }
    }

    // MARK: - Internal Playback

    private func startPlayback(at index: Int, using service: any SongPlayURLProviding) {
        guard queue.indices.contains(index) else { return }
        let song = queue[index]

        loadTask?.cancel()
        artworkTask?.cancel()
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        removeItemNotifications()
        player.pause()

        currentIndex = index
        currentSong = song
        refreshUpcomingShuffleIndex()
        isPlaying = false
        isLoading = true
        isBuffering = false
        isSeeking = false
        seekGeneration &+= 1
        currentTime = 0
        duration = TimeInterval(song.durationMs) / 1000.0
        currentPlaySourceLabel = nil
        isPlayingTrial = false
        statusMessage = nil
        currentPlaySourceIsLocal = false
        currentPlayInfoIsUnblocked = false
        currentPlayURL = nil
        if fallbackRetrySongId != song.id {
            fallbackRetrySongId = nil
        }

        updateNowPlayingInfo()
        loadNowPlayingArtworkIfNeeded(for: song)

        loadTask = Task { @MainActor in
            do {
                let playableURL: URL
                if let localURL = song.localFileURL {
                    guard FileManager.default.fileExists(atPath: localURL.path) else {
                        if !Task.isCancelled {
                            isLoading = false
                            statusMessage = "本地音频文件不存在或已被移除"
                        }
                        return
                    }
                    playableURL = localURL
                    currentPlaySourceIsLocal = true
                } else if let offlineURL = localFileLookup?(song.id),
                          FileManager.default.fileExists(atPath: offlineURL.path) {
                    playableURL = offlineURL
                    currentPlaySourceLabel = "本地已下载"
                    isPlayingTrial = false
                    currentPlaySourceIsLocal = true
                } else {
                    guard let info = try await service.fetchSongPlayInfo(
                        id: song.id,
                        level: nil,
                        songTitle: song.name,
                        artistName: song.artistsText,
                        durationSeconds: song.durationMs / 1000
                    ) else {
                        if !Task.isCancelled {
                            isLoading = false
                            statusMessage = "暂无可播放链接（可登录网易云 VIP 或开启音源解锁）"
                        }
                        return
                    }
                    playableURL = info.url
                    currentPlayInfoIsUnblocked = info.isUnblocked
                    if info.isUnblocked {
                        currentPlaySourceLabel = "音源匹配 · \(info.sourcePlatform ?? "第三方")"
                        isPlayingTrial = false
                    } else if info.isFreeTrial {
                        let secsText = info.freeTrialSeconds.map { "\($0)秒" } ?? "片段"
                        currentPlaySourceLabel = "VIP 试听 (\(secsText))"
                        isPlayingTrial = true
                        statusMessage = "当前为 VIP 试听片段，点击右上角可登录或配置解锁音源"
                    }
                }
                if Task.isCancelled { return }
                currentPlayURL = playableURL

                if enableSystemMediaIntegration {
                    try activateAudioSessionIfNeeded()
                }

                let item = makePlayerItem(for: playableURL)
                attachItemObservers(to: item)
                player.replaceCurrentItem(with: item)
                player.play()
                isPlaying = true
                isLoading = false
                updateNowPlayingInfo()
            } catch {
                if !Task.isCancelled {
                    isLoading = false
                    isBuffering = false
                    isPlaying = false
                    statusMessage = "播放失败: \(error.localizedDescription)"
                }
            }
        }
    }

    private func activateAudioSessionIfNeeded() throws {
        let session = AVAudioSession.sharedInstance()
        if !audioSessionConfigured {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
            audioSessionConfigured = true
            return
        }
        do {
            try session.setActive(true)
        } catch {
            // Re-configure category and retry once if the session was invalidated externally
            audioSessionConfigured = false
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
            audioSessionConfigured = true
        }
    }

    private func makePlayerItem(for url: URL) -> AVPlayerItem {
        let asset = AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
        )
        return AVPlayerItem(asset: asset)
    }

    private func setupPlayerObservers() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let secs = time.seconds
            Task { @MainActor [weak self] in
                guard let self else { return }
                if !self.isSeeking && secs.isFinite && secs >= 0 {
                    self.currentTime = secs
                }
                if let itemDuration = self.player.currentItem?.duration.seconds,
                   itemDuration.isFinite,
                   itemDuration > 0 {
                    self.duration = itemDuration
                }
            }
        }

        timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let status = player.timeControlStatus
            let hasItem = player.currentItem != nil
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch status {
                case .playing:
                    self.isBuffering = false
                    self.isPlaying = true
                case .waitingToPlayAtSpecifiedRate:
                    self.isBuffering = hasItem
                case .paused:
                    self.isBuffering = false
                    if !self.isLoading {
                        self.isPlaying = false
                    }
                @unknown default:
                    break
                }
                self.updateNowPlayingInfo()
            }
        }
    }

    private func attachItemObservers(to item: AVPlayerItem) {
        itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let status = item.status
            let errorMessage = item.error?.localizedDescription
            let itemDuration = item.duration.seconds
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch status {
                case .failed:
                    self.handleItemPlaybackFailure(rawErrorMessage: errorMessage)
                case .readyToPlay:
                    if itemDuration.isFinite && itemDuration > 0 {
                        self.duration = itemDuration
                    }
                    self.updateNowPlayingInfo()
                default:
                    break
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handlePlaybackDidFinish()
            }
        }

        failedToEndObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification,
            object: item,
            queue: .main
        ) { [weak self] notification in
            let errMessage = (notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.handleItemPlaybackFailure(rawErrorMessage: errMessage, fallbackMessage: "播放中断，请重试")
            }
        }
    }

    private func handlePlaybackDidFinish() {
        switch playbackMode {
        case .repeatOne:
            seek(toSeconds: 0)
            player.play()
            isPlaying = true
            updateNowPlayingInfo()
        case .repeatAll, .shuffle:
            if canGoNext {
                playNext()
            } else {
                isPlaying = false
                currentTime = 0
                updateNowPlayingInfo()
            }
        }
    }

    private func handleItemPlaybackFailure(
        rawErrorMessage: String?,
        fallbackMessage: String = "音频加载失败"
    ) {
        if !currentPlaySourceIsLocal,
           currentPlayInfoIsUnblocked,
           let song = currentSong,
           fallbackRetrySongId != song.id,
           let svc = activeService {
            fallbackRetrySongId = song.id
            let failedURL = currentPlayURL
            svc.invalidateCachedPlayURL(for: song.id)

            loadTask?.cancel()
            isLoading = true
            isBuffering = false
            isPlaying = false
            statusMessage = "当前音源不可用，正在切换备用音源..."

            loadTask = Task { @MainActor [weak self] in
                guard let self else { return }
                let info = try? await svc.fetchSongPlayInfo(
                    id: song.id,
                    level: .standard,
                    songTitle: song.name,
                    artistName: song.artistsText,
                    durationSeconds: song.durationMs / 1000
                )
                guard !Task.isCancelled, self.currentSong?.id == song.id else { return }
                guard let info, !info.isFreeTrial, info.url != failedURL else {
                    self.isLoading = false
                    self.isBuffering = false
                    self.isPlaying = false
                    self.statusMessage = Self.formattedPlaybackError(rawErrorMessage, fallback: fallbackMessage)
                    self.updateNowPlayingInfo()
                    return
                }

                do {
                    if self.enableSystemMediaIntegration {
                        try self.activateAudioSessionIfNeeded()
                    }
                    self.currentPlayInfoIsUnblocked = info.isUnblocked
                    self.currentPlayURL = info.url
                    self.currentPlaySourceLabel = info.isUnblocked
                        ? "音源匹配 · \(info.sourcePlatform ?? "第三方")"
                        : nil
                    self.isPlayingTrial = false
                    self.statusMessage = nil

                    let item = self.makePlayerItem(for: info.url)
                    self.attachItemObservers(to: item)
                    self.player.replaceCurrentItem(with: item)
                    self.player.play()
                    self.isPlaying = true
                    self.isLoading = false
                    self.updateNowPlayingInfo()
                } catch {
                    self.isLoading = false
                    self.isBuffering = false
                    self.isPlaying = false
                    self.statusMessage = "播放失败: \(error.localizedDescription)"
                    self.updateNowPlayingInfo()
                }
            }
            return
        }

        isPlaying = false
        isLoading = false
        isBuffering = false
        statusMessage = Self.formattedPlaybackError(rawErrorMessage, fallback: fallbackMessage)
        updateNowPlayingInfo()
    }

    private static func formattedPlaybackError(_ raw: String?, fallback: String) -> String {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return fallback
        }
        if trimmed == "Cannot Complete Action" {
            return "音频加载失败（音源不可用或网络受限）"
        }
        return trimmed
    }

    private func handleMediaServicesReset() {
        loadTask?.cancel()
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        removeItemNotifications()
        timeControlObservation?.invalidate()
        timeControlObservation = nil
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }

        player.pause()
        player.replaceCurrentItem(with: nil)
        audioSessionConfigured = false

        player = Self.makePlayer()
        setupPlayerObservers()

        isPlaying = false
        isLoading = false
        isBuffering = false
        if currentSong != nil {
            statusMessage = "系统音频服务已重置，请点击重试"
        }
        updateNowPlayingInfo()
    }

    private func removeItemNotifications() {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        if let failedToEndObserver {
            NotificationCenter.default.removeObserver(failedToEndObserver)
            self.failedToEndObserver = nil
        }
    }

    // MARK: - Audio Session & Remote Command Center

    private func setupAudioSessionNotifications() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.didBecomeInactiveNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.wasPlayingBeforeInterruption = self.isPlaying
                self.player.pause()
                self.isPlaying = false
                self.updateNowPlayingInfo()
            }
        }

        resumptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.resumptionRecommendationNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let context = notification.userInfo?[AVAudioSession.resumptionContextKey] as? AVAudioSession.ResumptionContext
            let shouldResume = context?.recommendation == .shouldResume
            Task { @MainActor [weak self] in
                guard let self else { return }
                if shouldResume && self.wasPlayingBeforeInterruption {
                    try? self.activateAudioSessionIfNeeded()
                    self.player.play()
                    self.isPlaying = true
                    self.updateNowPlayingInfo()
                }
                self.wasPlayingBeforeInterruption = false
            }
        }

        mediaServicesResetObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleMediaServicesReset()
            }
        }

        routeChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let userInfo = notification.userInfo,
                  let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue),
                  reason == .oldDeviceUnavailable else {
                return
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.isPlaying {
                    self.player.pause()
                    self.isPlaying = false
                    self.updateNowPlayingInfo()
                }
            }
        }
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if !self.isPlaying {
                    self.togglePlayPause()
                }
            }
            return .success
        }

        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.isPlaying {
                    self.togglePlayPause()
                }
            }
            return .success
        }

        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.togglePlayPause()
            }
            return .success
        }

        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.playNext()
            }
            return .success
        }

        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.playPrevious()
            }
            return .success
        }

        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let targetTime = posEvent.positionTime
            Task { @MainActor [weak self] in
                self?.seek(toSeconds: targetTime)
            }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        guard enableSystemMediaIntegration, let song = currentSong else { return }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.name,
            MPMediaItemPropertyArtist: song.artistsText,
            MPMediaItemPropertyPlaybackDuration: duration > 0 ? duration : TimeInterval(song.durationMs) / 1000.0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
        ]
        if !song.albumName.isEmpty {
            info[MPMediaItemPropertyAlbumTitle] = song.albumName
        }
        if cachedArtworkSongId == song.id, let artwork = cachedMPArtwork {
            info[MPMediaItemPropertyArtwork] = artwork
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        WidgetSyncManager.shared.syncFromPlayer()
    }

    private func loadNowPlayingArtworkIfNeeded(for song: NCMSong) {
        guard enableSystemMediaIntegration else { return }
        if cachedArtworkSongId == song.id, cachedMPArtwork != nil { return }
        cachedArtworkSongId = song.id
        cachedMPArtwork = nil

        artworkTask?.cancel()
        artworkTask = Task { @MainActor in
            let image: UIImage?
            if let data = song.localArtworkData {
                let key = "local-\(song.localTrackUUID?.uuidString ?? "\(song.id)")"
                image = await ImageCache.shared.decodeLocalImage(data: data, cacheKey: key)
            } else if let url = song.artworkLargeURL ?? song.coverURL {
                image = await ImageCache.shared.loadImage(from: url)
            } else {
                image = nil
            }
            guard !Task.isCancelled, self.currentSong?.id == song.id, let image else { return }
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            self.cachedMPArtwork = artwork
            self.updateNowPlayingInfo()
            WidgetSyncManager.shared.syncFromPlayer(coverImage: image, forceReload: true)
        }
    }
}
