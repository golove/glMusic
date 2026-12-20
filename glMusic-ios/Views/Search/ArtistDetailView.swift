//
//  ArtistDetailView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftUI

struct ArtistDetailView: View {
    let artistId: Int
    var initialName: String = "歌手详情"
    var initialAvatarURL: URL? = nil

    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player

    @State private var artist: NCMArtist?
    @State private var briefDesc: String = ""
    @State private var hotSongs: [NCMSong] = []
    @State private var albums: [NCMAlbum] = []
    @State private var hasMoreAlbums = false
    @State private var isLoadingMoreAlbums = false
    @State private var selectedSection = 0
    @State private var isDescExpanded = false
    @State private var isLoading = true
    @State private var errorMessage: String?

    private var displayName: String {
        artist?.name ?? initialName
    }

    private var showsSectionPicker: Bool {
        !(isLoading && hotSongs.isEmpty && albums.isEmpty)
            && !(errorMessage != nil && hotSongs.isEmpty && albums.isEmpty)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if isLoading && hotSongs.isEmpty && albums.isEmpty {
                    DiscoverLoadingView(message: "正在加载歌手信息...")
                } else if let errorMessage, hotSongs.isEmpty && albums.isEmpty {
                    DiscoverErrorView(message: errorMessage) {
                        Task { await loadArtist() }
                    }
                } else {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if selectedSection == 0 {
                            hotSongsSection
                        } else {
                            albumsSection
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 360, alignment: .top)
                    .contentShape(Rectangle())
                    .horizontalSwipeSwitch(
                        canSwipePrevious: selectedSection > 0,
                        canSwipeNext: selectedSection < 1,
                        preserveLeadingEdgeBackSwipe: true,
                        onSwipePrevious: {
                            selectedSection = max(0, selectedSection - 1)
                        },
                        onSwipeNext: {
                            selectedSection = min(1, selectedSection + 1)
                        }
                    )
                }
            }
            .padding(.bottom, 24)
        }
        .refreshable {
            await loadArtist()
        }
        // 顶部卡片 + 分段选择器固定悬浮，列表向上滑时从它们底下穿过
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                headerCard
                    .padding(.horizontal, 16)
                    // 顶部少留空：卡片贴近状态栏下方，留一小条间距
                    .padding(.top, 2)
                    .padding(.bottom, 12)

                if showsSectionPicker {
                    Picker("歌手内容", selection: $selectedSection) {
                        Text("热门歌曲 (\(hotSongs.count))").tag(0)
                        Text("专辑 (\(albums.count))").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }
            // 头部区域的渐变毛玻璃，向上延伸盖住状态栏，
            // 否则列表会漏到时间那一带
            .background {
                ProgressiveEdgeBlur(edge: .top, tintOpacity: 0.22)
                    .ignoresSafeArea(edges: .top)
            }
        }
        .background { AppPageBackground().ignoresSafeArea(edges: .top) }
        .withBottomProgressiveBlur()
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        // 返回按钮隐藏后系统会连带关掉左边缘右滑返回，这里单独恢复手势
        .background(InteractivePopGestureEnabler())
        .task(id: artistId) {
            await loadArtist()
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                ArtworkImage(
                    url: artist?.avatarURL ?? initialAvatarURL,
                    cornerRadius: 48,
                    placeholderIcon: "person.fill"
                )
                .frame(width: 96, height: 96)
                .overlay {
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                }
                .shadow(color: .black.opacity(0.16), radius: 12, y: 5)

                VStack(alignment: .leading, spacing: 6) {
                    Text(displayName)
                        .font(.title2.bold())
                        .lineLimit(2)

                    if let alias = artist?.aliasText, !alias.isEmpty {
                        Text(alias)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    HStack(spacing: 12) {
                        if let musicSize = artist?.musicSize, musicSize > 0 {
                            Label("\(musicSize) 曲", systemImage: "music.note")
                        }
                        if let albumSize = artist?.albumSize, albumSize > 0 {
                            Label("\(albumSize) 专辑", systemImage: "opticaldisc")
                        }
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }

            if !briefDesc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isDescExpanded.toggle()
                    }
                } label: {
                    Text(briefDesc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(isDescExpanded ? 6 : 2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground).opacity(0.2))
                GeometryReader { geo in
                    ArtworkImage(
                        url: artist?.avatarURL ?? initialAvatarURL,
                        cornerRadius: 0,
                        placeholderIcon: "person.fill"
                    )
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .blur(radius: 42)
                    .opacity(0.26)
                    .mask(
                        LinearGradient(
                            colors: [.black, .black.opacity(0.45), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
        .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
    }

    @ViewBuilder
    private var hotSongsSection: some View {
        if hotSongs.isEmpty {
            ContentUnavailableView("暂无热门歌曲", systemImage: "music.note")
                .padding(.top, 28)
        } else {
            SectionHeaderView(
                title: "热门单曲",
                actionTitle: "播放全部",
                actionIcon: "play.fill"
            ) {
                player.playAll(hotSongs, using: ncmService)
            }
            .padding(.horizontal, 16)

            LazyVStack(spacing: 0) {
                ForEach(Array(hotSongs.enumerated()), id: \.element.id) { index, song in
                    SongRowView(
                        song: song,
                        rank: index + 1,
                        showArtwork: true,
                        isCurrent: player.currentSong?.id == song.id,
                        isPlaying: player.isPlaying
                    ) {
                        player.play(song: song, in: hotSongs, using: ncmService)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)

                    if index < hotSongs.count - 1 {
                        Divider()
                            .padding(.leading, 96)
                    }
                }
            }
            .frostedBackground(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private var albumsSection: some View {
        if albums.isEmpty {
            ContentUnavailableView("暂无专辑", systemImage: "opticaldisc")
                .padding(.top, 28)
        } else {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14)],
                spacing: 16
            ) {
                ForEach(albums) { album in
                    NavigationLink {
                        AlbumDetailView(
                            albumId: album.id,
                            initialTitle: album.name,
                            initialCoverURL: album.coverLargeURL
                        )
                    } label: {
                        AlbumCardView(album: album)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

            if hasMoreAlbums {
                Button {
                    Task { await loadMoreAlbums() }
                } label: {
                    HStack(spacing: 8) {
                        if isLoadingMoreAlbums {
                            ProgressView().controlSize(.small)
                        }
                        Text(isLoadingMoreAlbums ? "加载中..." : "加载更多专辑")
                            .font(.subheadline.weight(.medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .frostedBackground(in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isLoadingMoreAlbums)
                .padding(.horizontal, 16)
            }
        }
    }

    private func loadArtist() async {
        isLoading = true
        errorMessage = nil
        do {
            let overview = try await ncmService.fetchArtistOverview(id: artistId)
            artist = overview.artist
            briefDesc = overview.briefDesc
            hotSongs = overview.hotSongs
            albums = overview.albums
            hasMoreAlbums = overview.hasMoreAlbums
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func loadMoreAlbums() async {
        guard !isLoadingMoreAlbums else { return }
        isLoadingMoreAlbums = true
        do {
            let res = try await ncmService.fetchArtistAlbums(id: artistId, limit: 30, offset: albums.count)
            let existingIds = Set(albums.map(\.id))
            let newItems = res.albums.filter { !existingIds.contains($0.id) }
            albums.append(contentsOf: newItems)
            hasMoreAlbums = res.hasMore && !newItems.isEmpty
        } catch {
            // Keep existing albums on pagination error
        }
        isLoadingMoreAlbums = false
    }
}
