//
//  LikedSongsView.swift
//  glMusic
//

import SwiftUI
import os

/// 我喜欢的音乐：本地红心（未登录先存本地）+ 登录后网易云喜欢歌单，合并去重
struct LikedSongsView: View {
    @Environment(PlayerManager.self) private var player
    @State private var cloudSongs: [APISong] = []
    @State private var isLoading = true
    @State private var isLoggedIn = false
    @State private var tableWidth: CGFloat = 0

    /// 本地待同步的排前面，云端的跟后面
    private var songs: [APISong] {
        let localIds = Set(player.localLikedSongs.map(\.id))
        return player.localLikedSongs + cloudSongs.filter { !localIds.contains($0.id) }
    }

    var body: some View {
        let resolvedSongs = songs
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(resolvedSongs.indexed()) { item in
                    UnifiedSongRow(song: item.element, index: item.index + 1, allSongs: resolvedSongs)
                }
            }
            .measureTableWidth($tableWidth)
            .padding(.bottom, 80)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading) {
                    Text("我喜欢的音乐".localized)
                        .font(.largeTitle.bold())
                    if !resolvedSongs.isEmpty {
                        Text(subtitle(for: resolvedSongs))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 16)

                if isLoading {
                    ProgressView("加载中...".localized)
                        .frame(maxWidth: .infinity, minHeight: 80)
                } else if resolvedSongs.isEmpty {
                    Text("点了红心的歌曲会出现在这里，没登录也会先存在本地".localized)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                } else {
                    PlaybackActionBar(songs: resolvedSongs)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 12)
                    SongTableHeader()
                        .tableHeaderFrame(measuredWidth: tableWidth)
                }  
            }
            .background(.ultraThinMaterial)
        }
        .task { await loadLikedSongs() }
    }

    private func subtitle(for resolvedSongs: [APISong]) -> String {
        var text = String(format: "%d 首歌曲".localized, resolvedSongs.count)
        if !isLoggedIn && !player.localLikedSongs.isEmpty {
            text += " · " + "登录后自动同步到网易云".localized
        }
        return text
    }

    private func loadLikedSongs() async {
        isLoading = true
        await player.backfillLocalLikedQuality()
        // 游客 cookie 也算 isLoggedIn，必须拿到真实账号资料才算登录
        guard let profile = try? await NetworkManager.shared.loginStatus(),
              let uid = profile.userId else {
            isLoggedIn = false
            isLoading = false
            return
        }
        isLoggedIn = true
        // 先把本地红心同步上去，再拉云端歌单
        await player.loadLikedSongs(uid: uid)
        do {
            let playlists = try await NetworkManager.shared.userPlaylists(uid: uid, limit: 50)
            let created = playlists.filter { $0.userId == uid }
            // 喜欢歌单是创建歌单里的第一个，名字形如「xxx喜欢的音乐」
            let liked = created.first { $0.name.contains("喜欢的音乐") } ?? created.first
            if let liked {
                let pageSize = 200
                var allSongs: [APISong] = []
                var seenIds = Set<Int>()
                var offset = 0
                let expectedTotal = liked.trackCount ?? Int.max

                while offset < expectedTotal {
                    guard !Task.isCancelled else { return }
                    let batch = try await NetworkManager.shared.playlistTracks(id: liked.id, limit: pageSize, offset: offset)
                    guard !batch.isEmpty else { break }
                    let uniqueNew = batch.filter { seenIds.insert($0.id).inserted }
                    allSongs.append(contentsOf: uniqueNew)
                    offset += batch.count
                    if batch.count < pageSize { break }
                }
                cloudSongs = allSongs
                player.cacheSyncedLikedSongs(allSongs)
            }
        } catch {
            AppLogger.ui.error("LikedSongsView 加载失败: \(error.localizedDescription, privacy: .public)")
        }
        isLoading = false
    }
}

#Preview {
    LikedSongsView()
        .environment(PlayerManager())
        .environment(ThemeManager.shared)
        .environment(LanguageManager.shared)
}
