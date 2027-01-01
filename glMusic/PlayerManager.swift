//
//  PlayerManager.swift
//  glMusic
//
//  Created by go love on 10/23/26.
//

import SwiftUI
import AVFoundation
import MediaPlayer
import os
import NeteaseCloudMusicAPI

@MainActor
@Observable
final class PlayerManager {

    static weak var shared: PlayerManager?

    // MARK: - Observed UI Playback State

    var currentAudioSpec: AudioQualitySpec?
    var currentSong: APISong?
    var currentArtwork: NSImage?
    var isPlaying: Bool = false {
        didSet {
            MenuBarIconManager.shared.updatePlaybackState(isPlaying: isPlaying)
        }
    }
    @ObservationIgnored var currentTime: TimeInterval = 0
    /// 独立 1Hz 秒级更新状态：专供时间文本绑定
    var currentSecond: Int = 0
    /// 独立 4Hz 进度条平滑状态：专供进度滑块绑定
    var sliderProgress: Double = 0.0
    var duration: TimeInterval = 0
    var volume: Double = 0.7 {
        didSet {
            userDefaults.set(volume, forKey: "player_volume")
            if !isCrossfading {
                player.volume = Float(volume * sleepFadeGain)
            }
        }
    }
    var soundQuality: SoundQualityType = .exhigh {
        didSet {
            userDefaults.set(soundQuality.rawValue, forKey: "player_sound_quality")
            if currentSong != nil, isPlaying {
                qualityReloadTask?.cancel()
                qualityReloadTask = Task { [weak self] in
                    await self?.reloadCurrentSongWithNewQuality()
                }
            }
        }
    }
    var isShuffled: Bool = false
    var repeatMode: RepeatMode = .off
    var isLoading: Bool = false

    var isCrossfadeEnabled: Bool = false {
        didSet { userDefaults.set(isCrossfadeEnabled, forKey: "player_crossfade_enabled_v2") }
    }
    var crossfadeDuration: Double = 3.0 {
        didSet { userDefaults.set(crossfadeDuration, forKey: "player_crossfade_duration") }
    }

    // MARK: - UI Visibility States

    var isShowingLyrics: Bool = false {
        didSet { if oldValue != isShowingLyrics { updateTimeObserverFrequencyIfNeeded() } }
    }
    var isPersonalFMViewVisible: Bool = false {
        didSet { if oldValue != isPersonalFMViewVisible { updateTimeObserverFrequencyIfNeeded() } }
    }
    var isMainWindowVisible: Bool = true {
        didSet {
            if oldValue != isMainWindowVisible {
                updateTimeObserverFrequencyIfNeeded()
                if isMainWindowVisible {
                    flushObservedPlaybackState()
                }
            }
        }
    }
    var isShowingQueue: Bool = false

    // MARK: - Lyrics, Likes, Playlist & Mode

    var lyrics: [LyricLine] = []
    var currentLyricIndex: Int = 0
    var currentLyricSource: LyricSourceKind = .none
    var lyricTimeOffset: TimeInterval = 0
    var isLoadingLyrics: Bool = false
    var likedSongIds: Set<Int> = []
    /// 未登录时点红心的歌曲先存本地，登录后同步到网易云
    var localLikedSongs: [APISong] = []
    /// 真实账号是否已登录（游客 cookie 不算，isLoggedIn 只看 cookie 会误判）
    var isAccountLoggedIn = false
    var playlist: [APISong] = []
    var currentIndex: Int = -1
    var isPersonalFM: Bool = false
    var currentPlaylistId: Int?

    // MARK: - Non-Observed Internal Engine & Tasks (消除高频 @Observable 无效通知)

    @ObservationIgnored var sleepFadeGain: Double = 1.0 {
        didSet {
            if !isCrossfading {
                player.volume = Float(volume * sleepFadeGain)
            }
        }
    }
    @ObservationIgnored var fadePlayer = AVPlayer()
    @ObservationIgnored var isCrossfading: Bool = false
    @ObservationIgnored var crossfadeTask: Task<Void, Never>?
    @ObservationIgnored var crossfadingTargetSong: APISong?
    @ObservationIgnored var crossfadingTargetItem: AVPlayerItem?
    @ObservationIgnored var crossfadingTargetSpec: AudioQualitySpec?
    @ObservationIgnored var crossfadingTargetLyrics: [LyricLine]?
    @ObservationIgnored var crossfadingTargetLyricSource: LyricSourceKind = .none

    @ObservationIgnored var isFetchingFMSongs: Bool = false
    @ObservationIgnored var lastFmFetchTime: Date = .distantPast

    @ObservationIgnored var player = AVPlayer()
    @ObservationIgnored var timeObserver: Any?
    @ObservationIgnored var endObserverToken: NSObjectProtocol?
    @ObservationIgnored var itemStatusObserver: NSKeyValueObservation?
    @ObservationIgnored var currentPlaybackTask: Task<Void, Never>?
    @ObservationIgnored var tapAttachTask: Task<Void, Never>?
    @ObservationIgnored var volumeFadeTask: Task<Void, Never>?
    @ObservationIgnored var qualityReloadTask: Task<Void, Never>?
    @ObservationIgnored var nextStepTask: Task<Void, Never>?
    @ObservationIgnored var artworkTask: Task<Void, Never>?
    @ObservationIgnored var failureSkipTask: Task<Void, Never>?
    @ObservationIgnored var pendingSeekId: UUID?
    @ObservationIgnored var currentSessionId = UUID()

    @ObservationIgnored var latestPlaybackTime: TimeInterval = 0
    @ObservationIgnored private var karaokeTickHandlers: [UUID: @MainActor (TimeInterval) -> Void] = [:]
    @ObservationIgnored var preloadedSongId: Int?
    @ObservationIgnored var preloadedItem: AVPlayerItem?
    @ObservationIgnored var preloadedLyrics: [LyricLine]?
    @ObservationIgnored var preloadedLyricSource: LyricSourceKind = .none
    @ObservationIgnored var preloadedAudioSpec: AudioQualitySpec?
    @ObservationIgnored var nextShuffledIndex: Int?
    @ObservationIgnored var preloadingTask: Task<Void, Never>?
    @ObservationIgnored var preloadRequestId = UUID()
    @ObservationIgnored var failureConsecutiveCount: Int = 0
    @ObservationIgnored var currentTimeObserverTimescale: Int32 = 4

    // MARK: - Non-Observed Karaoke Tick Channel (零 SwiftUI @Observable 通知)

    func addKaraokeTickHandler(_ handler: @escaping @MainActor (TimeInterval) -> Void) -> UUID {
        let token = UUID()
        karaokeTickHandlers[token] = handler
        return token
    }

    func removeKaraokeTickHandler(_ token: UUID) {
        karaokeTickHandlers.removeValue(forKey: token)
    }

    func notifyKaraokeTick(at rawSeconds: TimeInterval) {
        guard !karaokeTickHandlers.isEmpty else { return }
        let effective = max(0, rawSeconds + lyricTimeOffset)
        for handler in karaokeTickHandlers.values {
            handler(effective)
        }
    }

    // MARK: - Live Lyric Timing & Offset Controls

    /// 供需要实时播放进度的调用方读取（叠加当前曲目的歌词偏移）
    func liveLyricTime() -> TimeInterval {
        let base: TimeInterval
        if isPlaying && pendingSeekId == nil && !Self.isPreview {
            let secs = player.currentTime().seconds
            base = (secs.isFinite && secs >= 0) ? secs : latestPlaybackTime
        } else {
            base = latestPlaybackTime
        }
        return max(0, base + lyricTimeOffset)
    }

    func loadLyricOffset(for songId: Int) {
        let key = "lyric_offset_\(songId)"
        let stored = userDefaults.double(forKey: key)
        lyricTimeOffset = max(-10.0, min(10.0, stored))
    }

    func adjustLyricOffset(by delta: TimeInterval) {
        guard let songId = currentSong?.id else { return }
        let clamped = max(-10.0, min(10.0, ((lyricTimeOffset + delta) * 10.0).rounded() / 10.0))
        lyricTimeOffset = clamped
        let key = "lyric_offset_\(songId)"
        if abs(clamped) < 0.01 {
            userDefaults.removeObject(forKey: key)
        } else {
            userDefaults.set(clamped, forKey: key)
        }
        synchronizeLyricPosition(at: latestPlaybackTime)
        notifyKaraokeTick(at: latestPlaybackTime)
    }

    func resetLyricOffset() {
        guard let songId = currentSong?.id else { return }
        lyricTimeOffset = 0
        userDefaults.removeObject(forKey: "lyric_offset_\(songId)")
        synchronizeLyricPosition(at: latestPlaybackTime)
        notifyKaraokeTick(at: latestPlaybackTime)
    }

    func rematchCurrentLyrics() async {
        guard let song = currentSong else { return }
        let sessionId = currentSessionId
        isLoadingLyrics = true
        let context = LyricTrackContext(
            songId: song.id,
            title: song.name,
            artist: song.displayArtist,
            durationMs: song.durationMs
        )
        let payload = await LyricsService.shared.fetchLyrics(for: context, forceRefresh: true)
        guard currentSessionId == sessionId, currentSong?.id == song.id else { return }
        lyrics = payload.lines
        currentLyricSource = payload.source
        synchronizeLyricPosition(at: currentTime)
        isLoadingLyrics = false

        if payload.source.isWordSynced,
           let yrc = payload.yrc,
           !yrc.isEmpty,
           DownloadManager.shared.isDownloaded(song.id) {
            DownloadManager.shared.saveUpgradedWordLyrics(
                songId: song.id,
                yrc: yrc,
                translation: payload.translation,
                romanization: payload.romanization
            )
        }
    }

    // MARK: - Computed & Helpers

    func seek(byProgress fraction: Double) {
        sliderProgress = max(0, min(1, fraction))
        seek(to: fraction * duration)
    }

    var currentTimeText: String { formatTime(Double(currentSecond)) }
    var remainingTimeText: String { "-" + formatTime(max(0, duration - Double(currentSecond))) }

    enum RepeatMode {
        case off, all, one
        var systemImage: String {
            self == .one ? "repeat.1" : "repeat"
        }
        var isActive: Bool { self != .off }
    }

    func formatTime(_ time: TimeInterval) -> String {
        let total = max(0, Int(time))
        let minutes = total / 60
        let seconds = total % 60
        return seconds < 10 ? "\(minutes):0\(seconds)" : "\(minutes):\(seconds)"
    }

    func resetPlaybackPosition(seekToZero: Bool = false) {
        latestPlaybackTime = 0
        currentTime = 0
        currentSecond = 0
        sliderProgress = 0
        currentLyricIndex = 0
        notifyKaraokeTick(at: 0)
        if seekToZero {
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }

    /// O(1) 零分配随机抽取除 currentIndex 以外的曲目下标
    func pickRandomOtherIndex() -> Int {
        guard playlist.count > 1 else { return 0 }
        let r = Int.random(in: 0..<(playlist.count - 1))
        return r >= currentIndex ? r + 1 : r
    }

    /// 将尚未在当前播放队列中的歌曲去重后追加至队尾，返回新增数量
    @discardableResult
    func appendUniqueSongs(_ candidates: [APISong]) -> Int {
        guard !candidates.isEmpty else { return 0 }
        let existing = Set(playlist.map(\.id))
        let unique = candidates.filter { !existing.contains($0.id) }
        guard !unique.isEmpty else { return 0 }
        playlist.append(contentsOf: unique)
        return unique.count
    }

    // MARK: - Init & Deinit

    static let isPreview = AppPaths.isPreview
    static let isRunningTests = AppPaths.isRunningTests

    @ObservationIgnored let userDefaults: UserDefaults

    init(userDefaults: UserDefaults? = nil) {
        let resolvedDefaults = userDefaults ?? (
            Self.isRunningTests
                ? (UserDefaults(suiteName: "com.golove.glMusic.tests.\(ProcessInfo.processInfo.processIdentifier)") ?? .standard)
                : .standard
        )
        self.userDefaults = resolvedDefaults
        Self.shared = self
        self.localLikedSongs = LocalLikedSongsStore.load(from: resolvedDefaults)
        self.likedSongIds = Set(self.localLikedSongs.map(\.id))

        guard !Self.isPreview else { return }

        if resolvedDefaults.object(forKey: "player_volume") != nil {
            volume = max(0.0, min(1.0, resolvedDefaults.double(forKey: "player_volume")))
        }
        player.volume = Float(volume)
        player.automaticallyWaitsToMinimizeStalling = true
        fadePlayer.automaticallyWaitsToMinimizeStalling = true

        if let savedQuality = resolvedDefaults.string(forKey: "player_sound_quality"),
           let quality = SoundQualityType(rawValue: savedQuality) {
            self.soundQuality = quality
        }
        self.isCrossfadeEnabled = resolvedDefaults.bool(forKey: "player_crossfade_enabled_v2")
        let savedCrossfade = resolvedDefaults.double(forKey: "player_crossfade_duration")
        if savedCrossfade > 0 { self.crossfadeDuration = savedCrossfade }

        setupTimeObserver()
        setupEndObserver()
        if !Self.isRunningTests {
            setupRemoteCommands()
        }
    }

    isolated deinit {
        if let observer = timeObserver { player.removeTimeObserver(observer) }
        if let endObserverToken { NotificationCenter.default.removeObserver(endObserverToken) }
        itemStatusObserver?.invalidate()
        currentPlaybackTask?.cancel()
        tapAttachTask?.cancel()
        preloadingTask?.cancel()
        crossfadeTask?.cancel()
        volumeFadeTask?.cancel()
        qualityReloadTask?.cancel()
        nextStepTask?.cancel()
        artworkTask?.cancel()
        failureSkipTask?.cancel()
    }
}
