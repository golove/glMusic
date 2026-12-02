//
//  PlayerManager+Preload.swift
//  glMusic
//
//  Created by go love on 10/23/26.
//

import SwiftUI
import AVFoundation
import NeteaseCloudMusicAPI

extension PlayerManager {

    // MARK: - Preloading Engine (下一首音频毫秒级预加载)

    func getNextSong() -> APISong? {
        guard !playlist.isEmpty else { return nil }
        if repeatMode == .one {
            return currentSong
        }
        if isPersonalFM {
            let nextIdx = currentIndex + 1
            if nextIdx < playlist.count {
                return playlist[nextIdx]
            }
            return nil
        }
        if isShuffled {
            if playlist.count == 1 { return playlist.first }
            let otherIndices = playlist.indices.filter { $0 != currentIndex }
            if let randomIdx = otherIndices.randomElement() {
                return playlist[randomIdx]
            }
            return playlist.first
        } else {
            let nextIdx = (currentIndex + 1) % playlist.count
            return playlist[nextIdx]
        }
    }

    func triggerPreloadNextSongIfNeeded() {
        if isPersonalFM {
            fetchMoreFMSongsIfNeeded()
        } else if isInfiniteRoamingEnabled {
            checkAndPrefetchInfiniteRoaming()
        }

        guard let nextSong = getNextSong(), nextSong.id != currentSong?.id else { return }
        if preloadedSongId == nextSong.id || preloadingTask != nil { return }

        let requestId = UUID()
        preloadRequestId = requestId
        preloadingTask = Task { [weak self] in
            guard let self = self else { return }
            await self.preloadSong(nextSong, requestId: requestId)
        }
    }

    func preloadSong(_ song: APISong, requestId: UUID) async {
        var targetItem: AVPlayerItem?

        // 预取音频直链（依次检查：离线下载 -> 本地流媒体磁盘缓存 -> 异步直链解析）
        if let localURL = DownloadManager.shared.localAudioURL(for: song.id) {
            targetItem = Self.makePlayerItem(url: localURL)
        } else if let cachedURL = await StreamingCacheManager.shared.cachedAudioURL(for: song.id) {
            targetItem = Self.makePlayerItem(url: cachedURL)
        } else if song.id > 0 {
            do {
                var urlStr = try await NetworkManager.shared.songURL(id: song.id, level: soundQuality.rawValue)
                if urlStr == nil || urlStr?.isEmpty == true {
                    urlStr = try await NetworkManager.shared.songURL(id: song.id, level: "standard")
                }
                if urlStr == nil || urlStr?.isEmpty == true {
                    urlStr = try await NetworkManager.shared.songURLMatch(id: song.id)
                }
                if let finalUrl = urlStr, let url = URL(string: finalUrl) {
                    targetItem = Self.makePlayerItem(url: url)
                }
            } catch {
                #if DEBUG
                print("⚠️ [glMusic] 预解析下一首直链异常: \(error)")
                #endif
            }
        }

        // 预取歌词并解析
        var targetLyrics: [LyricLine]?
        if let localLrc = DownloadManager.shared.localLyrics(for: song.id) {
            let localTrans = DownloadManager.shared.localTranslation(for: song.id)
            targetLyrics = LyricsService.shared.parseLyrics(yrc: nil, lrc: localLrc, translation: localTrans)
        } else if song.id > 0 {
            if let resp = try? await NetworkManager.shared.lyrics(id: song.id) {
                targetLyrics = LyricsService.shared.parseLyrics(
                    yrc: resp.yrc?.lyric,
                    lrc: resp.lrc?.lyric,
                    translation: resp.tlyric?.lyric
                )
            }
        }

        guard let item = targetItem else {
            if self.preloadRequestId == requestId {
                self.preloadedSongId = song.id
                self.preloadingTask = nil
            }
            return
        }

        if !Task.isCancelled,
           self.preloadRequestId == requestId,
           self.getNextSong()?.id == song.id,
           self.currentSong?.id != song.id {
            self.preloadedSongId = song.id
            self.preloadedItem = item
            self.preloadedLyrics = targetLyrics
            #if DEBUG
            print("⚡️ [glMusic] 下一首音频与歌词预加载就绪: 《\(song.name)》 (ID: \(song.id))")
            #endif
        }
        if self.preloadRequestId == requestId {
            self.preloadingTask = nil
        }
    }

    func invalidatePreload() {
        if isCrossfading {
            cancelCrossfade()
        }
        preloadRequestId = UUID()
        preloadingTask?.cancel()
        preloadingTask = nil
        preloadedSongId = nil
        preloadedItem = nil
        preloadedLyrics = nil
    }
}
