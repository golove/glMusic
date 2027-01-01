//
//  AlbumDetailView.swift
//  glMusic
//
//  Created by go love on 10/26/26.
//

import SwiftUI
import os

struct AlbumDetailView: View {
    let albumId: Int
    var onBack: (() -> Void)?
    @Environment(ThemeManager.self) private var themeManager

    @State private var album: APIAlbumDetail?
    @State private var songs: [APISong] = []
    @State private var isLoading = true
    @State private var tableWidth: CGFloat = 0

    private var compactSubtitle: String? {
        var parts: [String] = []
        if let artistName = album?.artist?.name, !artistName.isEmpty {
            parts.append(artistName)
        }
        if let size = album?.size, size > 0 {
            parts.append("%d 首歌曲".localized(with: size))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        CollapsingDetailScrollView(
            onBack: onBack,
            coverURL: album?.coverUrl ?? album?.picUrl,
            coverPlaceholderIcon: "square.stack",
            title: album?.name ?? "专辑".localized,
            compactSubtitle: compactSubtitle,
            expandedCoverSize: 180,
            expandedHeaderHeight: 196,
            collapsedHeaderHeight: 60,
            tableHeaderHeight: songs.isEmpty ? 0 : 22
        ) {
            VStack(alignment: .leading, spacing: 6) {
                Text("专辑".localized)
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                Text(album?.name ?? "专辑".localized)
                    .font(.system(size: 26, weight: .bold))
                    .lineLimit(2)

                if let artistName = album?.artist?.name {
                    Text(artistName)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(themeManager.accentColor)
                }

                HStack(spacing: 6) {
                    if let year = album?.publishYear, !year.isEmpty {
                        Text(year)
                    }
                    if let size = album?.size, size > 0 {
                        Text("· %d 首歌曲".localized(with: size))
                    }
                    if let company = album?.company, !company.isEmpty {
                        Text(String(format: "· %@".localized, company))
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

                Spacer(minLength: 4)

                PlaybackActionBar(
                    songs: songs,
                    playTitle: "播放全部".localized,
                    downloadTitle: "下载专辑".localized,
                    downloadHelpText: "下载此专辑全部歌曲到本地".localized
                )
                .padding(.bottom, 10)
            }
            .padding(.top, 10)
            .frame(height: 196)
        } compactTrailing: {
            if !songs.isEmpty {
                PlaybackActionBar(
                    songs: songs,
                    playTitle: "播放全部".localized,
                    downloadTitle: "下载专辑".localized,
                    downloadHelpText: "下载此专辑全部歌曲到本地".localized,
                    isCompact: true
                )
            }
        } tableHeader: {
            if !songs.isEmpty {
                SongTableHeader(showAlbum: false)
                    .tableHeaderFrame(measuredWidth: tableWidth)
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if isLoading {
                    ProgressView("加载专辑中...".localized)
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else if songs.isEmpty {
                    ContentStateView(icon: "music.note", title: "暂无歌曲数据".localized)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(songs.indexed()) { item in
                            UnifiedSongRow(
                                song: item.element,
                                index: item.index + 1,
                                allSongs: songs,
                                showCover: false,
                                showAlbum: false,
                                artistWidth: 160
                            )
                        }
                    }
                    .measureTableWidth($tableWidth)

                    if let desc = album?.description, !desc.isEmpty {
                        ExpandableDescriptionView(title: "专辑介绍".localized, text: desc.localized)
                            .padding(.horizontal, 24)
                            .padding(.top, 24)
                    }

                    if let pubDate = album?.publishDateText, !pubDate.isEmpty {
                        Text("发行于 %@".localized(with: pubDate))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 24)
                            .padding(.top, 16)
                    }

                    Spacer(minLength: 80)
                }
            }
        }
        .task { await loadAlbum() }
    }

    private func loadAlbum() async {
        isLoading = true
        do {
            let res = try await NetworkManager.shared.albumDetail(id: albumId)
            album = res.album
            songs = res.songs ?? []
        } catch {
            AppLogger.ui.error("加载专辑失败: \(error.localizedDescription, privacy: .public)")
        }
        isLoading = false
    }
}

#Preview {
    AlbumDetailView(albumId: 32311)
        .environment(PlayerManager())
        .environment(ThemeManager.shared)
        .environment(LanguageManager.shared)
}
