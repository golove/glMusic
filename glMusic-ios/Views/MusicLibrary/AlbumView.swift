//
//  AlbumView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftData
import SwiftUI

struct AlbumView: View {
    var pageInsets: EdgeInsets = EdgeInsets(top: 158, leading: 0, bottom: 112, trailing: 0)

    @Environment(\.modelContext) private var modelContext
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player

    @Query(sort: \SavedAlbum.savedAt, order: .reverse) private var savedAlbums: [SavedAlbum]
    @Query(sort: \LocalTrack.addedAt, order: .reverse) private var localTracks: [LocalTrack]

    struct LocalAlbumGroup: Identifiable {
        var id: String { "\(name)|\(artist)" }
        let name: String
        let artist: String
        let artworkData: Data?
        let tracks: [LocalTrack]
    }

    private var localAlbumGroups: [LocalAlbumGroup] {
        let withAlbum = localTracks.filter { !$0.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let grouped = Dictionary(grouping: withAlbum) { track in
            "\(track.album)||\(track.artist)"
        }
        return grouped.values.compactMap { group -> LocalAlbumGroup? in
            guard let first = group.first else { return nil }
            return LocalAlbumGroup(
                name: first.album,
                artist: first.artist,
                artworkData: group.compactMap(\.artworkData).first,
                tracks: group
            )
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: pageInsets.top)

                if savedAlbums.isEmpty && localAlbumGroups.isEmpty {
                    ContentUnavailableView(
                        "暂无专辑",
                        systemImage: "opticaldisc",
                        description: Text("在「发现」或「搜索」中点亮专辑右上角红心收藏，或导入带专辑标签的本地音乐")
                    )
                    .padding(.top, 60)
                } else {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        if !savedAlbums.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionHeaderView(
                                    title: "收藏专辑",
                                    subtitle: "共 \(savedAlbums.count) 张在线专辑"
                                )
                                .padding(.horizontal, 16)

                                LazyVGrid(columns: columns, spacing: 16) {
                                    ForEach(savedAlbums) { album in
                                        NavigationLink {
                                            AlbumDetailView(
                                                albumId: album.albumId,
                                                initialTitle: album.name,
                                                initialCoverURL: album.coverLargeURL
                                            )
                                        } label: {
                                            VStack(alignment: .leading, spacing: 6) {
                                                ArtworkImage(url: album.coverURL, cornerRadius: 12, placeholderIcon: "opticaldisc")
                                                    .aspectRatio(1, contentMode: .fit)
                                                    .shadow(color: .black.opacity(0.06), radius: 6, y: 3)

                                                Text(album.name)
                                                    .font(.footnote.weight(.medium))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)

                                                Text(album.artistName)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                modelContext.delete(album)
                                                try? modelContext.save()
                                            } label: {
                                                Label("取消收藏", systemImage: "heart.slash")
                                            }
                                        }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }

                        if !localAlbumGroups.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionHeaderView(
                                    title: "本地专辑",
                                    subtitle: "根据本地音频标签自动聚合"
                                )
                                .padding(.horizontal, 16)

                                LazyVGrid(columns: columns, spacing: 16) {
                                    ForEach(localAlbumGroups) { group in
                                        NavigationLink {
                                            LocalAlbumDetailView(group: group, tracks: group.tracks)
                                        } label: {
                                            VStack(alignment: .leading, spacing: 6) {
                                                ArtworkImage(url: nil, localData: group.artworkData, localCacheKey: group.id, cornerRadius: 12, placeholderIcon: "opticaldisc")
                                                    .aspectRatio(1, contentMode: .fit)
                                                    .shadow(color: .black.opacity(0.06), radius: 6, y: 3)

                                                Text(group.name)
                                                    .font(.footnote.weight(.medium))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)

                                                Text("\(group.artist) · \(group.tracks.count) 首")
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                    .padding(.vertical, 12)
                }

                Color.clear.frame(height: pageInsets.bottom)
            }
        }
        .background(Color.clear)
        .contentMargins(.top, pageInsets.top, for: .scrollIndicators)
        .contentMargins(.bottom, pageInsets.bottom, for: .scrollIndicators)
        .ignoresSafeArea(.all, edges: [.top, .bottom])
    }
}

// MARK: - Local Album Detail

private struct LocalAlbumDetailView: View {
    let group: AlbumView.LocalAlbumGroup
    let tracks: [LocalTrack]

    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player

    private var playableSongs: [NCMSong] {
        tracks.map { $0.toPlayableSong() }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    ArtworkImage(url: nil, localData: group.artworkData, localCacheKey: group.id, cornerRadius: 14, placeholderIcon: "opticaldisc")
                        .frame(width: 100, height: 100)
                        .shadow(color: .black.opacity(0.1), radius: 8, y: 3)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(group.name)
                            .font(.headline)
                            .lineLimit(2)
                        Text(group.artist)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("本地专辑 · \(playableSongs.count) 首")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                }
                .padding(14)
                .frostedBackground(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.top, 12)

                if !playableSongs.isEmpty {
                    SectionHeaderView(
                        title: "曲目列表",
                        actionTitle: "播放全部",
                        actionIcon: "play.fill"
                    ) {
                        player.playAll(playableSongs, using: ncmService)
                    }
                    .padding(.horizontal, 16)

                    LazyVStack(spacing: 0) {
                        ForEach(Array(playableSongs.enumerated()), id: \.element.id) { index, song in
                            SongRowView(
                                song: song,
                                rank: index + 1,
                                showArtwork: false,
                                isCurrent: player.currentSong?.id == song.id,
                                isPlaying: player.isPlaying
                            ) {
                                player.play(song: song, in: playableSongs, using: ncmService)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)

                            if index < playableSongs.count - 1 {
                                Divider()
                                    .padding(.leading, 44)
                            }
                        }
                    }
                    .frostedBackground(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 24)
        }
        .background { AppPageBackground() }
        .withBottomProgressiveBlur()
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        AlbumView()
    }
    .modelContainer(for: [LocalTrack.self, CustomPlaylist.self, SavedPlaylistSong.self, SavedOnlinePlaylist.self, SavedAlbum.self], inMemory: true)
    .environment(NCMService())
    .environment(AudioPlayerManager())
    .environment(AppRouter())
}
