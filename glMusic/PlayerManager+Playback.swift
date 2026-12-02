//
//  PlayerManager+Playback.swift
//  glMusic
//
//  Created by go love on 10/23/26.
//

import SwiftUI
import AVFoundation
import NeteaseCloudMusicAPI

extension PlayerManager {

    // MARK: - Playback Controls

    func pause() {
        cancelCrossfade()
        currentPlaybackTask?.cancel()
        if player.timeControlStatus == .playing && player.volume > 0.05 {
            let startVol = player.volume
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                for step in 1...3 {
                    self.player.volume = startVol * Float(3 - step) / 3.0
                    try? await Task.sleep(for: .milliseconds(5))
                }
                self.player.pause()
                self.player.volume = Float(self.volume)
            }
        } else {
            player.pause()
        }
        isPlaying = false
        updateNowPlaying()
    }

    func resume() {
        let targetVol = Float(volume)
        player.volume = 0
        player.play()
        isPlaying = true
        updateNowPlaying()
        if targetVol > 0 {
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                for step in 1...4 {
                    try? await Task.sleep(for: .milliseconds(6))
                    self.player.volume = targetVol * Float(step) / 4.0
                }
                self.player.volume = targetVol
            }
        }
    }

    func playOrResume() {
        if currentSong != nil {
            resume()
        } else if let first = playlist.first {
            play(first)
        }
    }

    func togglePlay() {
        if isPlaying {
            player.pause()
            isPlaying = false
            updateNowPlaying()
        } else {
            // 1. 如果播放项不存在或处于失败状态，但有当前歌曲，则重新发起网络请求并播放
            if player.currentItem == nil || player.currentItem?.status == .failed {
                if let song = currentSong {
                    play(song)
                    return
                }
            }

            // 2. 检查是否在末尾或接近末尾（播放完毕或拖动到了末尾）
            let atEnd: Bool = {
                if duration > 0 && currentTime >= duration - 0.5 {
                    return true
                }
                if let item = player.currentItem {
                    let currentSec = item.currentTime().seconds
                    let durationSec = item.duration.seconds
                    if durationSec.isFinite && durationSec > 0 && currentSec >= durationSec - 0.5 {
                        return true
                    }
                }
                return false
            }()

            if atEnd {
                currentTime = 0
                currentLyricIndex = 0
                player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        if !finished || self.player.currentItem?.status == .failed {
                            if let song = self.currentSong {
                                self.play(song)
                                return
                            }
                        }
                        self.player.play()
                        self.isPlaying = true
                        self.updateNowPlaying()
                    }
                }
                isPlaying = true
                updateNowPlaying()
                return
            }

            player.play()
            isPlaying = true
            updateNowPlaying()
        }
    }

    func next() {
        if isPersonalFM {
            fetchMoreFMSongsIfNeeded()
            let nextIndex = currentIndex + 1
            if nextIndex < playlist.count {
                currentIndex = nextIndex
                play(playlist[currentIndex])
            } else {
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    if let newSongs = try? await NetworkManager.shared.personalFm(), !newSongs.isEmpty {
                        self.playlist.append(contentsOf: newSongs)
                        self.currentIndex = nextIndex
                        if self.playlist.indices.contains(self.currentIndex) {
                            self.play(self.playlist[self.currentIndex])
                        }
                    }
                }
            }
            return
        }

        guard !playlist.isEmpty else { return }

        // 心动模式与相似歌曲无限漫游：播完当前队列时自动接入相似歌曲流，永不停止
        if isInfiniteRoamingEnabled && currentIndex >= playlist.count - 1 && !isShuffled && repeatMode != .one {
            let seedSong = currentSong ?? playlist.last!
            let queueIds = Set(playlist.map(\.id))
            let playlistId = currentPlaylistId
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                let roaming = await NetworkManager.shared.fetchInfiniteRoamingSongs(
                    seedSong: seedSong,
                    playlistId: playlistId,
                    excludeSongIds: queueIds
                )
                if !roaming.isEmpty {
                    let existing = Set(self.playlist.map(\.id))
                    let toAdd = roaming.filter { !existing.contains($0.id) }
                    if !toAdd.isEmpty {
                        self.playlist.append(contentsOf: toAdd)
                        self.currentIndex += 1
                        if self.playlist.indices.contains(self.currentIndex) {
                            self.play(self.playlist[self.currentIndex])
                            return
                        }
                    }
                }
                // 若未能获取到相似歌曲，循环回到首首
                self.currentIndex = 0
                self.play(self.playlist[0])
            }
            return
        }

        if isShuffled {
            currentIndex = Int.random(in: 0..<playlist.count)
        } else {
            let nextIndex = currentIndex + 1
            currentIndex = (nextIndex >= 0 && nextIndex < playlist.count) ? nextIndex : 0
        }
        guard playlist.indices.contains(currentIndex) else { return }
        play(playlist[currentIndex])
    }

    func previous() {
        if currentTime > 3 {
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            currentTime = 0
            currentLyricIndex = 0
            updateNowPlaying()
            return
        }
        guard !playlist.isEmpty else { return }
        if isPersonalFM {
            if currentIndex > 0 {
                currentIndex -= 1
                play(playlist[currentIndex])
            } else {
                player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
                currentTime = 0
                currentLyricIndex = 0
                updateNowPlaying()
            }
            return
        }
        let prevIndex = currentIndex - 1
        currentIndex = (prevIndex >= 0 && prevIndex < playlist.count) ? prevIndex : max(0, playlist.count - 1)
        guard playlist.indices.contains(currentIndex) else { return }
        play(playlist[currentIndex])
    }

    func toggleShuffle() {
        isShuffled.toggle()
        invalidatePreload()
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off:  repeatMode = .all
        case .all:  repeatMode = .one
        case .one:  repeatMode = .off
        }
        invalidatePreload()
    }

    // MARK: - 音质即时无缝切换重载

    func reloadCurrentSongWithNewQuality() async {
        guard let song = currentSong, song.id > 0 else { return }
        invalidatePreload()
        let currentPos = currentTime
        let wasPlaying = isPlaying
        isLoading = true
        do {
            var (urlStr, audioSpec) = try await NetworkManager.shared.songURLWithSpec(
                id: song.id,
                level: soundQuality.rawValue
            )
            if urlStr == nil || urlStr?.isEmpty == true {
                (urlStr, audioSpec) = try await NetworkManager.shared.songURLWithSpec(
                    id: song.id,
                    level: "standard"
                )
            }
            if urlStr == nil || urlStr?.isEmpty == true {
                urlStr = try await NetworkManager.shared.songURLMatch(id: song.id)
                if urlStr != nil {
                    audioSpec = AudioQualitySpec(
                        level: "exhigh",
                        format: "MP3",
                        bitrate: 320000,
                        sampleRate: 44100,
                        bitDepth: 16,
                        size: 0
                    )
                }
            }

            guard let finalUrl = urlStr, let url = URL(string: finalUrl) else {
                if currentSong?.id == song.id { isLoading = false }
                return
            }

            guard currentSong?.id == song.id else { return }

            self.currentAudioSpec = audioSpec

            let item = Self.makePlayerItem(url: url)
            guard currentSong?.id == song.id else { return }
            await AudioSpectrumManager.shared.attachTap(to: item)
            setupItemStatusObserver(for: item, songId: song.id)
            player.replaceCurrentItem(with: item)
            if currentPos > 0 {
                let targetTime = CMTime(seconds: currentPos, preferredTimescale: 44100)
                let tolerance = CMTime(value: 20, timescale: 1000)
                await player.seek(to: targetTime, toleranceBefore: tolerance, toleranceAfter: tolerance)
            }
            if wasPlaying {
                player.volume = Float(volume)
                player.play()
                isPlaying = true
            }
            isLoading = false
            updateNowPlaying()
        } catch {
            print("❌ 切换音质重新加载失败: \(error)")
            isLoading = false
        }
    }
}
