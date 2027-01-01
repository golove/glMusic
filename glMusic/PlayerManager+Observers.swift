//
//  PlayerManager+Observers.swift
//  glMusic
//
//  Created by go love on 10/23/26.
//

import SwiftUI
import AVFoundation
import MediaPlayer
import NeteaseCloudMusicAPI

extension PlayerManager {

    // MARK: - Media Center & Now Playing Integration

    func updateNowPlaying() {
        NowPlayingService.shared.update(
            song: currentSong,
            duration: duration,
            currentTime: currentTime,
            isPlaying: isPlaying
        )
    }

    /// 异步拉取封面（支持任务取消、CDN 动态尺寸、磁盘二级缓存复用，彻底去除无用的 GPU 高斯模糊）
    func fetchArtwork(for song: APISong, sessionId: UUID) {
        artworkTask?.cancel()
        // 切歌先清旧封面，加载期间不显示上一首的图
        if currentSessionId == sessionId {
            currentArtwork = nil
        }

        if Self.isRunningTests {
            return
        }

        let localCoverURL = DownloadManager.shared.localCoverURL(for: song.id)
        let remoteCoverStr = song.coverUrl

        if localCoverURL == nil && (remoteCoverStr?.isEmpty ?? true) {
            if self.currentSessionId == sessionId {
                self.currentArtwork = nil
                NowPlayingService.shared.clearArtwork()
            }
            return
        }

        artworkTask = Task { @MainActor [weak self] in
            var loadedImage: NSImage?

            if let localURL = localCoverURL {
                let cgImage = await Task.detached(priority: .userInitiated) {
                    downsample(url: localURL, maxPixelSize: 1024)
                }.value
                if let cgImage {
                    loadedImage = NSImage(
                        cgImage: cgImage,
                        size: NSSize(width: cgImage.width, height: cgImage.height)
                    )
                }
            }

            if loadedImage == nil, !Task.isCancelled, let remoteStr = remoteCoverStr, !remoteStr.isEmpty {
                loadedImage = await ImagePipelineManager.shared.loadImage(
                    for: remoteStr,
                    targetSize: 512,
                    scale: 2.0
                )
            }

            guard !Task.isCancelled, let self, self.currentSessionId == sessionId else { return }
            if let nsImage = loadedImage {
                self.currentArtwork = nsImage
                NowPlayingService.shared.setArtwork(nsImage)
            } else {
                self.currentArtwork = nil
                NowPlayingService.shared.clearArtwork()
            }
        }
    }

    func setupRemoteCommands() {
        NowPlayingService.shared.setupRemoteCommands(
            onPlay: { [weak self] in self?.resume() },
            onPause: { [weak self] in self?.pause() },
            onToggle: { [weak self] in self?.togglePlay() },
            onNext: { [weak self] in self?.next() },
            onPrevious: { [weak self] in self?.previous() },
            onSeek: { [weak self] time in self?.seek(to: time) }
        )
    }

    // MARK: - Observers

    private var isLyricsTimingActive: Bool {
        let isMainContentVisible = isMainWindowVisible && (isShowingLyrics || isPersonalFMViewVisible)
        return isMainContentVisible || DesktopLyricsManager.shared.isShowing
    }

    private var isAnyPlaybackUIVisible: Bool {
        isMainWindowVisible
            || DesktopLyricsManager.shared.isShowing
            || (MenuBarIconManager.shared.popover?.isShown ?? false)
    }

    private var targetTimeObserverTimescale: Int32 {
        if isLyricsTimingActive { return 15 }
        return isAnyPlaybackUIVisible ? 4 : 1
    }

    func flushObservedPlaybackState() {
        let currentSeconds = latestPlaybackTime
        guard currentSeconds.isFinite else { return }
        if abs(currentTime - currentSeconds) > 0.001 {
            currentTime = currentSeconds
        }
        let currentProgress = duration > 0 ? currentSeconds / duration : 0
        if abs(sliderProgress - currentProgress) > 0.0005 {
            sliderProgress = currentProgress
        }
        let sec = Int(currentSeconds)
        if currentSecond != sec {
            currentSecond = sec
        }
        if !lyrics.isEmpty {
            let effectiveTime = max(0, currentSeconds + lyricTimeOffset)
            let newIdx = LyricsService.shared.findLyricIndex(
                at: effectiveTime,
                in: lyrics,
                currentIndex: currentLyricIndex
            )
            if currentLyricIndex != newIdx {
                currentLyricIndex = newIdx
            }
        }
    }

    func updateTimeObserverFrequencyIfNeeded() {
        let targetTimescale = targetTimeObserverTimescale
        if currentTimeObserverTimescale != targetTimescale || timeObserver == nil {
            currentTimeObserverTimescale = targetTimescale
            setupTimeObserver()
        }
    }

    func setupTimeObserver() {
        if let existing = timeObserver {
            player.removeTimeObserver(existing)
            timeObserver = nil
        }

        let isLyricsActive = isLyricsTimingActive
        let targetTimescale = targetTimeObserverTimescale
        currentTimeObserverTimescale = targetTimescale
        var tickCounter = 0

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: targetTimescale),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                let currentSeconds = time.seconds
                guard currentSeconds.isFinite else { return }

                if self.pendingSeekId != nil {
                    if abs(currentSeconds - self.latestPlaybackTime) < 0.35 {
                        self.pendingSeekId = nil
                    } else {
                        return
                    }
                }

                tickCounter &+= 1
                self.latestPlaybackTime = currentSeconds
                self.currentTime = currentSeconds

                // 15Hz 硬件歌词扫光直推（零 SwiftUI @Observable 通知）
                self.notifyKaraokeTick(at: currentSeconds)

                let anyUIVisible = self.isAnyPlaybackUIVisible

                // 4Hz 进度条状态更新（主窗口/菜单栏/桌面歌词均不可见时跳过 UI 状态写入）
                if anyUIVisible && (!isLyricsActive || (tickCounter % 4 == 0)) {
                    let currentProgress = self.duration > 0 ? currentSeconds / self.duration : 0
                    if abs(self.sliderProgress - currentProgress) > 0.0005 {
                        self.sliderProgress = currentProgress
                    }
                }

                if anyUIVisible && !self.lyrics.isEmpty {
                    let effectiveTime = max(0, currentSeconds + self.lyricTimeOffset)
                    let newIdx = LyricsService.shared.findLyricIndex(
                        at: effectiveTime,
                        in: self.lyrics,
                        currentIndex: self.currentLyricIndex
                    )
                    if self.currentLyricIndex != newIdx {
                        self.currentLyricIndex = newIdx
                    }
                }

                // 1Hz 低频分支：秒级文本更新 + 预加载触发 + 交叉渐变触发（比 30Hz 少 30 倍无效判定）
                let sec = Int(currentSeconds)
                if self.currentSecond != sec {
                    self.currentSecond = sec

                    if self.duration > 0 {
                        let remaining = self.duration - currentSeconds
                        if (self.duration > 15 && remaining <= 15) || (currentSeconds / self.duration) >= 0.8 {
                            self.triggerPreloadNextSongIfNeeded()
                        }
                        if self.isCrossfadeEnabled && !self.isCrossfading && self.duration > 8
                            && self.repeatMode != .one && remaining <= self.crossfadeDuration && remaining >= 0.5 {
                            self.triggerNaturalCrossfade()
                        }
                    }
                }
            }
        }
    }

    func setupEndObserver() {
        if let existing = endObserverToken {
            NotificationCenter.default.removeObserver(existing)
            endObserverToken = nil
        }

        endObserverToken = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let endedItemID = (notification.object as? AVPlayerItem).map(ObjectIdentifier.init)
            MainActor.assumeIsolated {
                guard let self else { return }

                if self.isCrossfading {
                    if self.crossfadingTargetItem != nil {
                        self.completeCrossfadeImmediately()
                        return
                    }
                    self.cancelCrossfade()
                }

                if let endedItemID,
                   let currentItem = self.player.currentItem,
                   endedItemID != ObjectIdentifier(currentItem) {
                    return
                }

                if SleepTimerManager.shared.activeOption == .endOfSong {
                    SleepTimerManager.shared.handleSongEnded()
                    return
                }

                switch self.repeatMode {
                case .one:
                    self.resetPlaybackPosition()
                    self.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                        Task { @MainActor [weak self] in
                            self?.player.play()
                            self?.isPlaying = true
                            self?.updateNowPlaying()
                        }
                    }
                case .all:
                    self.next()
                case .off:
                    if self.currentIndex < self.playlist.count - 1 || self.isPersonalFM {
                        self.next()
                    } else {
                        self.isPlaying = false
                        self.resetPlaybackPosition(seekToZero: true)
                        self.updateNowPlaying()
                    }
                }
            }
        }
    }
}
