//
//  RecommendView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftUI

struct RecommendView: View {
    var pageInsets: EdgeInsets = EdgeInsets(top: 158, leading: 0, bottom: 112, trailing: 0)

    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    @State private var banners: [NCMBanner] = []
    @State private var currentBannerIndex = 0
    @State private var playlists: [NCMPlaylist] = []
    @State private var newSongs: [NCMSong] = []
    @State private var newestAlbums: [NCMAlbum] = []

    @State private var isLoading = false
    @State private var errorMessage: String?

    private var songColumns: [[NCMSong]] {
        stride(from: 0, to: newSongs.count, by: 3).map { start in
            Array(newSongs[start..<min(start + 3, newSongs.count)])
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: pageInsets.top)

                if isLoading && banners.isEmpty && playlists.isEmpty && newSongs.isEmpty {
                    DiscoverLoadingView(message: "正在为你定制推荐...")
                } else if let errorMessage, banners.isEmpty && playlists.isEmpty && newSongs.isEmpty {
                    DiscoverErrorView(message: errorMessage) {
                        Task { await loadAll(force: true) }
                    }
                } else {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        if !banners.isEmpty {
                            bannerSection
                        }

                        if !playlists.isEmpty {
                            playlistSection
                        }

                        if !newSongs.isEmpty {
                            newSongSection
                        }

                        if !newestAlbums.isEmpty {
                            newestAlbumSection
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
        .refreshable {
            await loadAll(force: true)
        }
        .task {
            await loadAll(force: false)
        }
    }

    // MARK: - Sections

    private var bannerSection: some View {
        VStack(spacing: 10) {
            TabView(selection: $currentBannerIndex) {
                ForEach(Array(banners.enumerated()), id: \.element.id) { index, banner in
                    Button {
                        handleBannerTap(banner)
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            ArtworkImage(url: banner.imageURL, cornerRadius: 18, placeholderIcon: "photo")
                                .frame(maxWidth: .infinity)
                                .frame(height: 162)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
                                }

                            if !banner.typeTitle.isEmpty {
                                Text(banner.typeTitle)
                                    .font(.caption2.bold())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(badgeColor(for: banner.titleColor), in: Capsule())
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
                                    .padding(10)
                            }
                        }
                        .shadow(color: .black.opacity(0.10), radius: 10, y: 5)
                        .padding(.horizontal, 16)
                    }
                    .buttonStyle(.plain)
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 172)

            if banners.count > 1 {
                HStack(spacing: 5) {
                    ForEach(banners.indices, id: \.self) { index in
                        let isActive = index == currentBannerIndex
                        Capsule()
                            .fill(isActive ? accent : Color.secondary.opacity(0.28))
                            .frame(width: isActive ? 16 : 6, height: 5)
                            .animation(.spring(response: 0.28, dampingFraction: 0.8), value: currentBannerIndex)
                    }
                }
            }
        }
    }

    private var playlistSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderView(title: "推荐歌单", subtitle: "精选热门与个性化歌单")
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(playlists) { playlist in
                        NavigationLink {
                            PlaylistDetailView(
                                playlistId: playlist.id,
                                initialTitle: playlist.name,
                                initialCoverURL: playlist.coverLargeURL
                            )
                        } label: {
                            PlaylistCardView(playlist: playlist)
                                .frame(width: 142)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var newSongSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderView(
                title: "推荐新歌",
                subtitle: "左右滑动发现每日好声音",
                actionTitle: "播放全部",
                actionIcon: "play.fill"
            ) {
                player.playAll(newSongs, using: ncmService)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(Array(songColumns.enumerated()), id: \.offset) { _, group in
                        VStack(spacing: 0) {
                            ForEach(Array(group.enumerated()), id: \.element.id) { rowIndex, song in
                                SongRowView(
                                    song: song,
                                    rank: nil,
                                    showArtwork: true,
                                    isCurrent: player.currentSong?.id == song.id,
                                    isPlaying: player.isPlaying
                                ) {
                                    player.play(song: song, in: newSongs, using: ncmService)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)

                                if rowIndex < group.count - 1 {
                                    Divider()
                                        .padding(.leading, 72)
                                }
                            }
                        }
                        .frame(width: 316)
                        .frostedBackground(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 16)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    private var newestAlbumSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderView(title: "最新专辑", subtitle: "近期重磅发行")
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(newestAlbums) { album in
                        NavigationLink {
                            AlbumDetailView(
                                albumId: album.id,
                                initialTitle: album.name,
                                initialCoverURL: album.coverLargeURL
                            )
                        } label: {
                            AlbumCardView(album: album)
                                .frame(width: 142)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Actions & Data

    private func loadAll(force: Bool) async {
        if !force && (!banners.isEmpty || !playlists.isEmpty || !newSongs.isEmpty) {
            return
        }
        isLoading = true
        errorMessage = nil

        async let bannerTask = fetchSafe { try await ncmService.fetchBanners() }
        async let playlistTask = fetchSafe { try await ncmService.fetchPersonalizedPlaylists(limit: 12) }
        async let songTask = fetchSafe { try await ncmService.fetchPersonalizedNewsongs(limit: 10) }
        async let albumTask = fetchSafe { try await ncmService.fetchNewestAlbums() }

        let (b, p, s, a) = await (bannerTask, playlistTask, songTask, albumTask)

        var firstError: String?
        switch b {
        case .success(let items): banners = items
        case .failure(let err): firstError = firstError ?? err.localizedDescription
        }
        switch p {
        case .success(let items): playlists = items
        case .failure(let err): firstError = firstError ?? err.localizedDescription
        }
        switch s {
        case .success(let items): newSongs = items
        case .failure(let err): firstError = firstError ?? err.localizedDescription
        }
        switch a {
        case .success(let items): newestAlbums = items
        case .failure(let err): firstError = firstError ?? err.localizedDescription
        }

        if banners.isEmpty && playlists.isEmpty && newSongs.isEmpty && newestAlbums.isEmpty {
            errorMessage = firstError ?? "暂时无法获取推荐数据，请稍后重试"
        }
        isLoading = false
    }

    private func fetchSafe<T>(_ work: () async throws -> T) async -> Result<T, Error> {
        do {
            return .success(try await work())
        } catch {
            return .failure(error)
        }
    }

    private func handleBannerTap(_ banner: NCMBanner) {
        switch banner.targetType {
        case 1 where banner.targetId > 0:
            Task {
                if let song = try? await ncmService.fetchSongDetail(id: banner.targetId) {
                    player.play(song: song, using: ncmService)
                }
            }
        case 10 where banner.targetId > 0:
            router?.push(.album(
                id: banner.targetId,
                title: banner.typeTitle.isEmpty ? "专辑详情" : banner.typeTitle,
                coverURL: banner.imageURL
            ))
        case 1000 where banner.targetId > 0:
            router?.push(.playlist(
                id: banner.targetId,
                title: banner.typeTitle.isEmpty ? "歌单详情" : banner.typeTitle,
                coverURL: banner.imageURL
            ))
        default:
            if let urlStr = banner.urlString,
               let url = NCMFormatters.httpsURL(from: urlStr) {
                openURL(url)
            }
        }
    }

    private func badgeColor(for titleColor: String) -> Color {
        switch titleColor.lowercased() {
        case "blue": return .blue.opacity(0.85)
        case "red": return .red.opacity(0.85)
        default: return .black.opacity(0.65)
        }
    }
}

#Preview {
    NavigationStack {
        RecommendView()
    }
    .environment(NCMService())
    .environment(AudioPlayerManager())
}
