//
//  PlayerManager+Crossfade.swift
//  glMusic
//
//  Created by go love on 10/23/26.
//

import SwiftUI
import AVFoundation
import NeteaseCloudMusicAPI

extension PlayerManager {

    // MARK: - Crossfade Execution (交叉渐变实现)

    func triggerNaturalCrossfade() {
        guard let nextSong = getNextSong(), nextSong.id != currentSong?.id else { return }
        isCrossfading = true
        crossfadingTargetSong = nextSong
        #if DEBUG
        print("🔀 [glMusic] 触发歌曲末尾平滑交叉渐变: 《\(currentSong?.name ?? "")》 ➔ 《\(nextSong.name)》 (时长: \(crossfadeDuration)s)")
        #endif

        crossfadeTask = Task { @MainActor [weak self] in
            guard let self = self else { return }

            // 准备下一首歌曲的 AVPlayerItem
            var nextItem: AVPlayerItem?
            if self.preloadedSongId == nextSong.id, let item = self.preloadedItem {
                nextItem = item
                self.preloadedItem = nil
                self.preloadedSongId = nil
            } else if let localURL = DownloadManager.shared.localAudioURL(for: nextSong.id) {
                nextItem = Self.makePlayerItem(url: localURL)
            } else if let cachedURL = await StreamingCacheManager.shared.cachedAudioURL(for: nextSong.id) {
                nextItem = Self.makePlayerItem(url: cachedURL)
            } else {
                if let urlStr = try? await NetworkManager.shared.songURL(
                    id: nextSong.id,
                    level: self.soundQuality.rawValue
                ),
                   let url = URL(string: urlStr) {
                    nextItem = Self.makePlayerItem(url: url)
                }
            }

            guard let incomingItem = nextItem, self.isCrossfading else {
                self.isCrossfading = false
                self.crossfadingTargetSong = nil
                self.crossfadingTargetItem = nil
                return
            }

            self.crossfadingTargetItem = incomingItem

            // 初始化淡入播放器并挂载音频频谱监听探针（待就绪起播后再切换活跃频谱源）
            guard self.isCrossfading else { return }
            await AudioSpectrumManager.shared.attachTap(to: incomingItem, activateImmediately: false)
            self.fadePlayer.replaceCurrentItem(with: incomingItem)
            self.fadePlayer.volume = 0.0

            // 等待淡入新曲目就绪 (KVO 异步挂起响应，0ms 盲等)
            let isReady = await self.waitUntilReadyToPlay(incomingItem)
            guard isReady, self.isCrossfading, !Task.isCancelled else {
                if !isReady {
                    self.cancelCrossfade()
                }
                return
            }

            AudioSpectrumManager.shared.activateTap(for: incomingItem)
            self.fadePlayer.play()

            let steps = max(10, Int(self.crossfadeDuration * 20))
            let sleepMs = UInt64((self.crossfadeDuration / Double(steps)) * 1000)

            for step in 1...steps {
                try? await Task.sleep(nanoseconds: sleepMs * 1_000_000)
                guard self.isCrossfading else { return }
                let progress = Double(step) / Double(steps)
                self.player.volume = Float(max(0, (1.0 - progress) * self.volume))
                self.fadePlayer.volume = Float(min(self.volume, progress * self.volume))
            }

            self.finishCrossfade(to: nextSong, with: incomingItem)
        }
    }

    func completeCrossfadeImmediately() {
        guard isCrossfading, let targetSong = crossfadingTargetSong, let targetItem = crossfadingTargetItem else {
            cancelCrossfade()
            return
        }
        crossfadeTask?.cancel()
        crossfadeTask = nil
        fadePlayer.volume = Float(volume)
        player.volume = 0.0
        finishCrossfade(to: targetSong, with: targetItem)
    }

    func finishCrossfade(to nextSong: APISong, with item: AVPlayerItem) {
        guard isCrossfading else { return }

        // 停止原主播放器
        player.pause()
        if let currentObs = timeObserver {
            player.removeTimeObserver(currentObs)
            timeObserver = nil
        }

        // 交换主次播放器
        let oldPlayer = player
        player = fadePlayer
        fadePlayer = oldPlayer

        fadePlayer.replaceCurrentItem(with: nil)
        fadePlayer.volume = 0.0
        player.volume = Float(volume)

        // 重新挂载监听
        setupTimeObserver()
        setupItemStatusObserver(for: item, songId: nextSong.id)

        // 更新状态
        currentSong = nextSong
        duration = Double(nextSong.durationMs) / 1000.0
        currentTime = player.currentTime().seconds
        currentSecond = Int(currentTime)
        if let idx = playlist.firstIndex(where: { $0.id == nextSong.id }) {
            currentIndex = idx
        }
        HistoryManager.shared.record(song: nextSong)
        UserDefaults.standard.set(nextSong.id, forKey: "last_played_song_id")
        let sessionId = UUID()
        self.currentSessionId = sessionId
        pendingSeekId = nil
        updateNowPlaying()
        fetchArtwork(for: nextSong, sessionId: sessionId)

        // 歌词平滑接管
        currentLyricIndex = 0
        Task {
            await loadLyrics(for: nextSong.id, sessionId: sessionId)
        }

        isCrossfading = false
        crossfadeTask = nil
        crossfadingTargetSong = nil
        crossfadingTargetItem = nil
        #if DEBUG
        print("✅ [glMusic] 交叉渐变平滑完成，现已无缝过渡至: 《\(nextSong.name)》")
        #endif
    }

    func cancelCrossfade() {
        guard isCrossfading else { return } // 核心防线：未处于交叉渐变期，绝不触发任何破坏性操作与音量突变
        crossfadeTask?.cancel()
        crossfadeTask = nil
        crossfadingTargetSong = nil
        crossfadingTargetItem = nil
        fadePlayer.pause()
        fadePlayer.replaceCurrentItem(with: nil)
        fadePlayer.volume = 0.0
        player.volume = Float(volume)
        AudioSpectrumManager.shared.activateTap(for: player.currentItem)
        isCrossfading = false
    }

    func toggleCrossfade() {
        isCrossfadeEnabled.toggle()
    }
}
