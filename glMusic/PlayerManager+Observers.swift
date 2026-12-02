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

    // MARK: - Media Center & Now Playing Integration (Delegated to NowPlayingService)

    func updateNowPlaying() {
        NowPlayingService.shared.update(
            song: currentSong,
            duration: duration,
            currentTime: currentTime,
            isPlaying: isPlaying
        )
    }

    func fetchArtwork(for song: APISong, sessionId: UUID) {
        // 1. 优先检查本地封面 (已下载歌曲或本地导入歌曲)
        if let localCoverURL = DownloadManager.shared.localCoverURL(for: song.id),
           let nsImage = NSImage(contentsOf: localCoverURL) {
            applyArtwork(nsImage, for: song, sessionId: sessionId)
            return
        }

        // 2. 本地不存在，异步拉取网络封面
        guard let coverUrl = song.coverUrl, let url = URL(string: coverUrl) else {
            if self.currentSessionId == sessionId {
                self.currentArtwork = nil
                self.currentBlurredArtwork = nil
            }
            return
        }
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let nsImage = NSImage(data: data) else { return }
            await MainActor.run { [weak self] in
                guard let self = self, self.currentSessionId == sessionId else { return }
                self.applyArtwork(nsImage, for: song, sessionId: sessionId)
            }
        }
    }

    func applyArtwork(_ nsImage: NSImage, for song: APISong, sessionId: UUID) {
        guard self.currentSessionId == sessionId else { return }
        self.currentArtwork = nsImage
        NowPlayingService.shared.setArtwork(nsImage)

        // 异步预生成高斯模糊背景小图
        Task.detached(priority: .userInitiated) { [weak self] in
            let blurred = NowPlayingService.generateBlurredArtwork(from: nsImage)
            await MainActor.run { [weak self] in
                guard let self = self, self.currentSessionId == sessionId else { return }
                self.currentBlurredArtwork = blurred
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

    /// 动态调节时间监听器刷新率：歌词处于可见状态（全屏歌词、桌面歌词或私人FM）时使用 30Hz (~33ms)，
    /// 普通主界面静置后台播放时直接降为 4Hz (250ms)，消除 80% 线程上下文切换与无效重排
    func updateTimeObserverFrequencyIfNeeded() {
        let isLyricsActive = isShowingLyrics || DesktopLyricsManager.shared.isShowing || isPersonalFM
        let targetTimescale: Int32 = isLyricsActive ? 30 : 4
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

        let isLyricsActive = isShowingLyrics || DesktopLyricsManager.shared.isShowing || isPersonalFM
        let targetTimescale: Int32 = isLyricsActive ? 30 : 4
        currentTimeObserverTimescale = targetTimescale

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: targetTimescale),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                let currentSeconds = time.seconds
                guard currentSeconds.isFinite else { return }

                // 拖动进度条寻道期间，校验 AVPlayer 是否已到达目标时间附近；若已到达立即释放，避免时钟冻结
                if self.pendingSeekId != nil {
                    if abs(currentSeconds - self.currentTime) < 0.35 {
                        self.pendingSeekId = nil
                    } else {
                        // 依然为 Seek 前的陈旧时间帧，跳过以防进度条与歌词短暂回跳
                        return
                    }
                }

                self.timeObserverTickCounter &+= 1

                self.currentTime = currentSeconds
                let sec = Int(currentSeconds)
                if self.currentSecond != sec {
                    self.currentSecond = sec
                }

                // 4Hz 进度条平滑状态更新 (当以 30Hz 驱动歌词时，每 7 个 tick 更新一次，消除 30Hz 高频重绘所有进度滑块)
                if !isLyricsActive || (self.timeObserverTickCounter % 7 == 0) {
                    let currentProgress = self.duration > 0 ? currentSeconds / self.duration : 0
                    if abs(self.sliderProgress - currentProgress) > 0.0005 {
                        self.sliderProgress = currentProgress
                    }
                }

                if !self.lyrics.isEmpty {
                    let offsetSec = LyricsStyleManager.shared.lyricOffsetMs / 1000.0
                    let effectiveT = max(0, currentSeconds - offsetSec)
                    let newIdx = LyricsService.shared.findLyricIndex(
                        at: effectiveT,
                        in: self.lyrics,
                        currentIndex: self.currentLyricIndex
                    )
                    if self.currentLyricIndex != newIdx {
                        self.currentLyricIndex = newIdx
                    }
                }

                // 距离当前曲目播完最后 15 秒以内（或已播放超过 80%）时，自动在后台静默预加载下一首歌曲直链与歌词
                let isNearEnd = self.duration > 15 && (self.duration - currentSeconds) <= 15
                let isNearEightyPercent = self.duration > 0 && (currentSeconds / self.duration) >= 0.8
                if isNearEnd || isNearEightyPercent {
                    self.triggerPreloadNextSongIfNeeded()
                }

                // 检查是否触发歌曲末尾音频平滑交叉渐变 (Crossfade)
                if self.isCrossfadeEnabled && !self.isCrossfading && self.duration > 8 && self.repeatMode != .one {
                    let remaining = self.duration - currentSeconds
                    if remaining <= self.crossfadeDuration && remaining >= 0.5 {
                        self.triggerNaturalCrossfade()
                    }
                }
            }
        }
    }

    func setupEndObserver() {
        NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            MainActor.assumeIsolated {
                guard let self else { return }

                // 1. 若当前正在进行歌曲末尾平滑交叉渐变 (Crossfade)，下一首已在淡入播放中！
                // 绝不能触发 self.next() 导致下一曲被打断并重新从 0 秒起播！应立即无缝加速完成交接。
                if self.isCrossfading {
                    if self.crossfadingTargetItem != nil {
                        self.completeCrossfadeImmediately()
                        return
                    } else {
                        self.cancelCrossfade()
                    }
                }

                // 2. 仅响应当前正在播放的 item 的结束通知
                if let item = notification.object as? AVPlayerItem,
                   let currentItem = self.player.currentItem,
                   item != currentItem {
                    return
                }

                // 3. 检查睡眠定时器是否设置了「播完当前歌曲后停止」
                if SleepTimerManager.shared.activeOption == .endOfSong {
                    SleepTimerManager.shared.handleSongEnded()
                    return
                }

                switch self.repeatMode {
                case .one:
                    self.currentTime = 0
                    self.currentLyricIndex = 0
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
                    if self.currentIndex < self.playlist.count - 1 {
                        self.next()
                    } else if self.isPersonalFM {
                        self.next()
                    } else if self.isInfiniteRoamingEnabled {
                        self.next()
                    } else {
                        self.isPlaying = false
                        self.currentTime = 0
                        self.currentLyricIndex = 0
                        self.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
                        self.updateNowPlaying()
                    }
                }
            }
        }
    }
}

// MARK: - SoundQualityType 扩展展示

extension SoundQualityType {
    public var displayName: String {
        switch self {
        case .standard: return "标准 (128K)".localized
        case .exhigh:   return "极高 (320K)".localized
        case .lossless: return "无损 (FLAC)".localized
        case .hires:    return "Hi-Res".localized
        case .jyeffect: return "高清环绕声".localized
        case .sky:      return "沉浸环绕声".localized
        case .jymaster: return "超清母带".localized
        }
    }

    public var shortBadge: String {
        switch self {
        case .standard: return "标准"
        case .exhigh:   return "极高"
        case .lossless: return "无损"
        case .hires:    return "Hi-Res"
        case .jyeffect: return "环绕声"
        case .sky:      return "沉浸声"
        case .jymaster: return "母带"
        }
    }
}
