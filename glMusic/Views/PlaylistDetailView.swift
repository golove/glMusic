//
//  PlaylistDetailView.swift
//  glMusic
//
//  Created by go love on 10/24/26.
//

import SwiftUI
import os

struct PlaylistDetailView: View {
    let playlistId: Int
    var onBack: (() -> Void)?

    @State private var playlist: APIPlaylist?
    @State private var songs: [APISong] = []
    @State private var isLoading = true
    @State private var tableWidth: CGFloat = 0

    var body: some View {
        CollapsingDetailScrollView(
            onBack: onBack,
            coverURL: playlist?.displayCover,
            coverPlaceholderIcon: "music.note.list",
            title: playlist?.name ?? "歌单".localized,
            compactSubtitle: playlist?.trackCount.map { String(format: "%d 首歌曲".localized, $0) },
            expandedCoverSize: 180,
            expandedHeaderHeight: 200,
            collapsedHeaderHeight: 60,
            tableHeaderHeight: songs.isEmpty ? 0 : 22
        ) {
            VStack(alignment: .leading, spacing: 8) {
                Text("歌单".localized)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                Text(playlist?.name ?? "歌单".localized)
                    .font(.title.bold())
                    .lineLimit(2)

                if let desc = playlist?.description, !desc.isEmpty {
                    Text(desc)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }

                if let count = playlist?.trackCount {
                    Text(String(format: "%d 首歌曲".localized, count))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                PlaybackActionBar(songs: songs, downloadHelpText: "下载此歌单中的全部歌曲到本地".localized)
                    .padding(.bottom, 12)
            }
            .padding(.top, 10)
            .frame(height: 200)
        } compactTrailing: {
            if !songs.isEmpty {
                PlaybackActionBar(
                    songs: songs,
                    downloadHelpText: "下载此歌单中的全部歌曲到本地".localized,
                    isCompact: true
                )
            }
        } tableHeader: {
            if !songs.isEmpty {
                SongTableHeader()
                    .tableHeaderFrame(measuredWidth: tableWidth)
            }
        } content: {
            if isLoading {
                ProgressView("加载中...".localized)
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else if songs.isEmpty {
                ContentStateView(icon: "music.note", title: "歌单暂无歌曲".localized)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(songs.indexed()) { item in
                        UnifiedSongRow(song: item.element, index: item.index + 1, allSongs: songs)
                    }
                }
                .measureTableWidth($tableWidth)
                .padding(.bottom, 80)
            }
        }
        .task { await loadPlaylist() }
    }

    private func loadPlaylist() async {
        isLoading = true
        do {
            let pageSize = 200
            async let detailTask = NetworkManager.shared.playlistDetail(id: playlistId)
            async let firstBatchTask = NetworkManager.shared.playlistTracks(id: playlistId, limit: pageSize, offset: 0)
            let (detail, firstBatch) = try await (detailTask, firstBatchTask)
            playlist = detail
            songs = firstBatch
            isLoading = false

            // 若歌单超过 200 首，自动分页拉取剩余全部歌曲
            let expectedTotal = detail?.trackCount ?? Int.max
            var offset = firstBatch.count
            var lastCount = firstBatch.count
            var seenIds = Set(firstBatch.map(\.id))

            while lastCount >= pageSize && offset < expectedTotal {
                guard !Task.isCancelled else { return }
                let nextBatch = try await NetworkManager.shared.playlistTracks(
                    id: playlistId,
                    limit: pageSize,
                    offset: offset
                )
                lastCount = nextBatch.count
                guard !nextBatch.isEmpty else { break }
                let uniqueNew = nextBatch.filter { seenIds.insert($0.id).inserted }
                if !uniqueNew.isEmpty {
                    songs.append(contentsOf: uniqueNew)
                }
                offset += nextBatch.count
            }
        } catch {
            AppLogger.ui.error("PlaylistDetail 加载失败: \(error.localizedDescription, privacy: .public)")
            isLoading = false
        }
    }
}

#Preview {
    PlaylistDetailView(playlistId: 1)
        .environment(PlayerManager())
        .environment(ThemeManager.shared)
        .environment(LanguageManager.shared)
        .frame(height: 800)
}
