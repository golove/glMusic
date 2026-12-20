//
//  AlbumDetailView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftData
import SwiftUI

struct AlbumDetailView: View {
    let albumId: Int
    var initialTitle: String = "专辑详情"
    var initialCoverURL: URL? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var modelContext
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?
    @Environment(SongDownloadManager.self) private var downloadManager: SongDownloadManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    @Query private var savedAlbums: [SavedAlbum]

    @State private var album: NCMAlbum?
    @State private var tracks: [NCMSong] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var isDescriptionExpanded = false

    private var isSaved: Bool {
        savedAlbums.contains { $0.albumId == albumId }
    }

    private var displayTitle: String {
        album?.name ?? initialTitle
    }

    private var displayCoverURL: URL? {
        album?.coverLargeURL ?? initialCoverURL
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if isLoading && tracks.isEmpty {
                    DiscoverLoadingView(message: "正在加载专辑曲目...")
                } else if let errorMessage, tracks.isEmpty {
                    DiscoverErrorView(message: errorMessage) {
                        Task { await loadDetail() }
                    }
                } else if tracks.isEmpty {
                    ContentUnavailableView(
                        "暂无歌曲",
                        systemImage: "opticaldisc",
                        description: Text("该专辑暂时没有可展示的曲目")
                    )
                    .padding(.top, 40)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { index, song in
                            SongRowView(
                                song: song,
                                rank: index + 1,
                                showArtwork: false,
                                isCurrent: player.currentSong?.id == song.id,
                                isPlaying: player.isPlaying
                            ) {
                                player.play(song: song, in: tracks, using: ncmService)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)

                            if index < tracks.count - 1 {
                                Divider()
                                    .padding(.leading, 48)
                            }
                        }
                    }
                    .frostedBackground(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
        }
        .refreshable {
            await loadDetail()
        }
        // 顶部卡片 + 操作行固定悬浮，列表向上滑时从它们底下穿过
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                headerSection
                    .padding(.horizontal, 16)
                    // 与歌手页一致：顶部少留空，留一小条间距
                    .padding(.top, 2)
                    .padding(.bottom, 12)

                if !tracks.isEmpty {
                    playAllBar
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
        .task(id: albumId) {
            await loadDetail()
        }
    }

    private var playAllBar: some View {
        HStack(spacing: 12) {
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                player.playAll(tracks, using: ncmService)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "play.fill")
                        .font(.subheadline.bold())
                    Text("播放全部")
                        .font(.subheadline.bold())
                    Text("(\(tracks.count))")
                        .font(.caption)
                        .opacity(0.85)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(accent, in: Capsule())
                .shadow(color: accent.opacity(0.26), radius: 8, y: 3)
            }
            .buttonStyle(.plain)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                toggleSave()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isSaved ? "heart.fill" : "heart")
                        .foregroundStyle(isSaved ? accent : Color.primary)
                    Text(isSaved ? "已收藏" : "收藏专辑")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background {
                    ZStack {
                        Capsule().fill(.ultraThinMaterial)
                        Capsule().fill(Color(.secondarySystemGroupedBackground).opacity(0.2))
                    }
                }
                .overlay(
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                )
            }
            .buttonStyle(.plain)

            if let downloadManager {
                let allDownloaded = !tracks.isEmpty && tracks.allSatisfy { downloadManager.isDownloaded($0) }
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    downloadManager.downloadAll(
                        tracks,
                        using: ncmService,
                        qualityLabel: ncmService.preferredQualityTitle,
                        modelContext: modelContext
                    )
                } label: {
                    Image(systemName: allDownloaded ? "checkmark.circle.fill" : "arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(allDownloaded ? accent : Color.primary)
                        .frame(width: 44, height: 44)
                        .background {
                            ZStack {
                                Circle().fill(.ultraThinMaterial)
                                Circle().fill(Color(.secondarySystemGroupedBackground).opacity(0.2))
                            }
                        }
                        .overlay(
                            Circle()
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)
                .disabled(allDownloaded)
                .accessibilityLabel(allDownloaded ? "已全部下载" : "下载专辑歌曲")
            }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                ArtworkImage(url: displayCoverURL, cornerRadius: 16, placeholderIcon: "opticaldisc")
                    .frame(width: 128, height: 128)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.7)
                    }
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)

                VStack(alignment: .leading, spacing: 7) {
                    Text(displayTitle)
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    if let artist = album?.artistName, !artist.isEmpty {
                        if let artistId = album?.artistId {
                            NavigationLink {
                                ArtistDetailView(artistId: artistId, initialName: artist)
                            } label: {
                                HStack(spacing: 4) {
                                    Label(artist, systemImage: "person.wave.2")
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(accent)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Label(artist, systemImage: "person.wave.2")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let dateText = album?.publishDateText, !dateText.isEmpty {
                        Text("发行时间：\(dateText)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    if let company = album?.company, !company.isEmpty {
                        Text("发行公司：\(company)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }

            if let desc = album?.description?.trimmingCharacters(in: .whitespacesAndNewlines),
               !desc.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isDescriptionExpanded.toggle()
                    }
                } label: {
                    Text(desc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(isDescriptionExpanded ? 6 : 2)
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
                    ArtworkImage(url: displayCoverURL, cornerRadius: 0, placeholderIcon: "opticaldisc")
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .blur(radius: 42)
                        .opacity(0.28)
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

    private func loadDetail() async {
        isLoading = true
        errorMessage = nil
        do {
            let result = try await ncmService.fetchAlbumDetail(id: albumId)
            album = result.album
            tracks = result.tracks
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func toggleSave() {
        if let existing = savedAlbums.first(where: { $0.albumId == albumId }) {
            modelContext.delete(existing)
        } else {
            let model = album ?? NCMAlbum(dict: [
                "id": albumId,
                "name": displayTitle,
                "picUrl": initialCoverURL?.absoluteString ?? "",
                "size": tracks.count
            ])
            if let model {
                modelContext.insert(SavedAlbum(album: model))
            }
        }
        try? modelContext.save()
    }
}
