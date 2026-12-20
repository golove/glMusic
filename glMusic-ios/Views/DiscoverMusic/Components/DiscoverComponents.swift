//
//  DiscoverComponents.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftData
import SwiftUI
import UIKit

// MARK: - App Page Background

struct AppPageBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    var body: some View {
        let theme = themeManager?.currentTheme ?? .oceanMint
        let accent = theme.accentColor(for: colorScheme)
        let secondaryGlow = theme.secondaryGlowColor(for: colorScheme)

        ZStack {
            LinearGradient(
                colors: theme.backgroundGradientColors(for: colorScheme),
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [accent.opacity(colorScheme == .dark ? 0.30 : 0.22), .clear],
                center: .topLeading,
                startRadius: 10,
                endRadius: 460
            )

            RadialGradient(
                colors: [secondaryGlow.opacity(colorScheme == .dark ? 0.22 : 0.16), .clear],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 500
            )

            RadialGradient(
                colors: [theme.previewColors[1].opacity(colorScheme == .dark ? 0.16 : 0.13), .clear],
                center: .init(x: 0.85, y: 0.32),
                startRadius: 10,
                endRadius: 380
            )

            RadialGradient(
                colors: [secondaryGlow.opacity(colorScheme == .dark ? 0.12 : 0.10), .clear],
                center: .init(x: 0.08, y: 0.72),
                startRadius: 10,
                endRadius: 360
            )
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.35), value: theme)
    }
}

// MARK: - Frosted Card Background

/// Translucent frosted-glass card background: ultra-thin material plus a
/// soft grouped-background tint, matching the detail-page headers.
struct FrostedBackground<S: Shape>: View {
    let shape: S

    var body: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(Color(.secondarySystemGroupedBackground).opacity(0.2))
        }
    }
}

/// Frosted background for List/Form rows (the list clips it to the section shape).
struct FrostedRowBackground: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Rectangle().fill(Color(.secondarySystemGroupedBackground).opacity(0.2))
        }
    }
}

extension View {
    func frostedBackground<S: Shape>(in shape: S) -> some View {
        background(FrostedBackground(shape: shape))
    }

    func frostedListRowBackground() -> some View {
        listRowBackground(FrostedRowBackground())
    }
}

// MARK: - Progressive Edge Blur & Page Insets

struct ProgressiveEdgeBlur: View {
    enum Edge {
        case top
        case bottom
    }

    let edge: Edge
    var tintOpacity: Double = 0.24

    var body: some View {
        let start: UnitPoint = edge == .top ? .top : .bottom
        let end: UnitPoint = edge == .top ? .bottom : .top

        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black.opacity(0.94), location: 0.44),
                            .init(color: .black.opacity(0.48), location: 0.74),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: start,
                        endPoint: end
                    )
                )

            LinearGradient(
                stops: [
                    .init(color: Color(.systemBackground).opacity(tintOpacity), location: 0.0),
                    .init(color: Color(.systemBackground).opacity(tintOpacity * 0.45), location: 0.55),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: start,
                endPoint: end
            )
        }
        .allowsHitTesting(false)
    }
}

private struct PageScrollInsetsKey: EnvironmentKey {
    static let defaultValue = EdgeInsets()
}

extension EnvironmentValues {
    var pageScrollInsets: EdgeInsets {
        get { self[PageScrollInsetsKey.self] }
        set { self[PageScrollInsetsKey.self] = newValue }
    }
}

extension View {
    func withBottomProgressiveBlur(height: CGFloat = 128) -> some View {
        overlay(alignment: .bottom) {
            ProgressiveEdgeBlur(edge: .bottom, tintOpacity: 0.22)
                .frame(height: height)
                .ignoresSafeArea(.all, edges: .bottom)
        }
    }
}

// MARK: - Artwork Image

struct ArtworkImage: View {
    let url: URL?
    var localData: Data? = nil
    var localCacheKey: String? = nil
    var cornerRadius: CGFloat = 12
    var placeholderIcon: String = "music.note"

    @State private var loadedImage: UIImage?
    @State private var hasAttemptedLoad = false

    private var taskKey: String {
        if let localData {
            return "local-\(localCacheKey ?? "\(localData.count)")"
        }
        return url?.absoluteString ?? "none"
    }

    private var immediateImage: UIImage? {
        if let loadedImage {
            return loadedImage
        }
        if localData != nil, let localCacheKey {
            return ImageCache.shared.cachedLocalImage(key: "local-\(localCacheKey)")
        }
        if let url {
            return ImageCache.shared.cachedImage(for: url)
        }
        return nil
    }

    var body: some View {
        Group {
            if let image = immediateImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity.animation(.easeOut(duration: 0.18)))
            } else {
                placeholderView
                    .overlay {
                        if url != nil && localData == nil && !hasAttemptedLoad {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: taskKey) {
            await loadIfNeeded()
        }
    }

    private func loadIfNeeded() async {
        if let localData {
            let key = "local-\(localCacheKey ?? "\(localData.count)")"
            if let cached = ImageCache.shared.cachedLocalImage(key: key) {
                loadedImage = cached
                hasAttemptedLoad = true
                return
            }
            let decoded = await ImageCache.shared.decodeLocalImage(data: localData, cacheKey: key)
            if !Task.isCancelled {
                loadedImage = decoded
                hasAttemptedLoad = true
            }
            return
        }

        guard let url else {
            loadedImage = nil
            hasAttemptedLoad = true
            return
        }

        if let cached = ImageCache.shared.cachedImage(for: url) {
            loadedImage = cached
            hasAttemptedLoad = true
            return
        }

        loadedImage = nil
        hasAttemptedLoad = false
        let fetched = await ImageCache.shared.loadImage(from: url)
        if !Task.isCancelled {
            loadedImage = fetched
            hasAttemptedLoad = true
        }
    }

    private var placeholderView: some View {
        ZStack {
            LinearGradient(
                colors: [Color(.systemGray5), Color(.systemGray6)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: placeholderIcon)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Play Count Badge

struct PlayCountBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            HStack(spacing: 3) {
                Image(systemName: "play.fill")
                    .font(.system(size: 8, weight: .bold))
                Text(NCMFormatters.formatCount(count))
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.black.opacity(0.45), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
            )
        }
    }
}

// MARK: - Section Header

struct SectionHeaderView: View {
    let title: String
    var subtitle: String? = nil
    var actionTitle: String? = nil
    var actionIcon: String? = nil
    var action: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title3.bold())
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 4) {
                        if let actionIcon {
                            Image(systemName: actionIcon)
                                .font(.caption2.weight(.bold))
                        }
                        Text(actionTitle)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(accent)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(accent.opacity(0.13), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Song Row

struct SongRowView: View {
    let song: NCMSong
    var rank: Int? = nil
    var showArtwork: Bool = true
    var isCurrent: Bool = false
    var isPlaying: Bool = false
    /// Card-style row used by playlist detail (zero-padded index, status tag, ellipsis menu).
    var cardStyle: Bool = false
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var modelContext
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?
    @Environment(SongDownloadManager.self) private var downloadManager: SongDownloadManager?

    @State private var showAddToPlaylist = false

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    var body: some View {
        rowContent
            .contextMenu { songActions }
            .sheet(isPresented: $showAddToPlaylist) {
                AddToPlaylistSheet(song: song)
            }
    }

    private var rowContent: some View {
        cardStyle ? AnyView(cardRow) : AnyView(standardRow)
    }

    private var standardRow: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onTap()
        } label: {
            HStack(spacing: 12) {
                if let rank {
                    Text("\(rank)")
                        .font(.subheadline.monospacedDigit().weight(rank <= 3 ? .bold : .medium))
                        .foregroundStyle(rank <= 3 ? accent : Color.secondary)
                        .frame(width: 26, alignment: .center)
                }

                if showArtwork {
                    ArtworkImage(
                        url: song.coverURL,
                        localData: song.localArtworkData,
                        localCacheKey: song.localTrackUUID?.uuidString,
                        cornerRadius: 9
                    )
                    .frame(width: 48, height: 48)
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
                    }
                    .overlay {
                        if isCurrent {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(.black.opacity(0.42))
                            Image(systemName: isPlaying ? "waveform" : "pause.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(song.name)
                            .font(.subheadline.weight(isCurrent ? .semibold : .medium))
                            .foregroundStyle(isCurrent ? accent : Color.primary)
                            .lineLimit(1)

                        if song.isLocal {
                            Text("本地")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.teal)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .stroke(.teal.opacity(0.7), lineWidth: 0.8)
                                )
                        } else if song.isVIPOnly {
                            Text("VIP")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .stroke(.orange.opacity(0.7), lineWidth: 0.8)
                                )
                        }
                    }

                    HStack(spacing: 4) {
                        Text(song.artistsText)
                            .lineLimit(1)
                        if !song.albumName.isEmpty {
                            Text("· \(song.albumName)")
                                .lineLimit(1)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let downloadManager, !song.isLocal {
                    switch downloadManager.state(for: song) {
                    case .downloaded:
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.caption)
                            .foregroundStyle(accent)
                    case .queued:
                        ProgressView()
                            .controlSize(.mini)
                    case .downloading(let progress):
                        ZStack {
                            Circle()
                                .stroke(Color.secondary.opacity(0.25), lineWidth: 2)
                            Circle()
                                .trim(from: 0, to: progress)
                                .stroke(accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        .frame(width: 14, height: 14)
                    case .failed:
                        Image(systemName: "exclamationmark.circle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    case .idle:
                        EmptyView()
                    }
                }

                if song.durationMs > 0 {
                    Text(song.durationFormatted)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                Button {
                    showAddToPlaylist = true
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .padding(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("添加到自建歌单")

                Image(systemName: isCurrent && isPlaying ? "pause.circle.fill" : "play.circle")
                    .font(.title3)
                    .foregroundStyle(isCurrent ? accent : Color.secondary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var cardRow: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onTap()
        } label: {
            HStack(spacing: 10) {
                Group {
                    if isCurrent {
                        Image(systemName: "waveform")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(accent)
                            .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                    } else if let rank {
                        Text(String(format: "%02d", rank))
                            .font(.system(size: 14).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 26, alignment: .center)

                ArtworkImage(
                    url: song.coverURL,
                    localData: song.localArtworkData,
                    localCacheKey: song.localTrackUUID?.uuidString,
                    cornerRadius: 10
                )
                .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 3) {
                    Text(song.name)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(isCurrent ? accent : Color.primary)
                        .lineLimit(1)
                    Text(song.albumName.isEmpty ? song.artistsText : "\(song.artistsText) · \(song.albumName)")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(song.isLocal || (downloadManager?.isDownloaded(song) ?? false) ? "本地" : "在线")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.05), in: Capsule())

                Menu {
                    songActions
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: 28, height: 36)
                        .contentShape(Rectangle())
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var songActions: some View {
            Button {
                onTap()
            } label: {
                Label(isCurrent && isPlaying ? "暂停" : "播放", systemImage: isCurrent && isPlaying ? "pause.fill" : "play.fill")
            }

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                player.insertNext(song, using: ncmService)
            } label: {
                Label("下一首播放", systemImage: "text.insert")
            }

            Button {
                showAddToPlaylist = true
            } label: {
                Label("添加到自建歌单", systemImage: "text.badge.plus")
            }

            if let downloadManager, !song.isLocal {
                switch downloadManager.state(for: song) {
                case .downloaded:
                    Button(role: .destructive) {
                        downloadManager.deleteDownload(songId: song.id, modelContext: modelContext)
                    } label: {
                        Label("删除离线下载", systemImage: "trash")
                    }
                case .queued, .downloading:
                    Button {
                        downloadManager.cancelDownload(songId: song.id)
                    } label: {
                        Label("取消下载", systemImage: "xmark.circle")
                    }
                case .idle, .failed:
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        downloadManager.download(
                            song: song,
                            using: ncmService,
                            qualityLabel: ncmService.preferredQualityTitle,
                            modelContext: modelContext
                        )
                    } label: {
                        Label("下载到本地", systemImage: "arrow.down.circle")
                    }
                }
            }

            if let router, let artistId = song.primaryArtistId {
                Button {
                    router.push(.artist(id: artistId, name: song.artistsText, avatarURL: nil))
                } label: {
                    Label("查看歌手", systemImage: "person.wave.2")
                }
            }

            if let router, song.albumId > 0 {
                Button {
                    router.push(.album(id: song.albumId, title: song.albumName.isEmpty ? "专辑详情" : song.albumName, coverURL: song.artworkLargeURL))
                } label: {
                    Label("查看专辑", systemImage: "opticaldisc")
                }
            }
    }
}

// MARK: - Playlist Card

struct PlaylistCardView: View {
    let playlist: NCMPlaylist
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack {
                ArtworkImage(url: playlist.coverURL, cornerRadius: 14, placeholderIcon: "music.note.list")
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
                    }

                VStack {
                    HStack {
                        Spacer()
                        PlayCountBadge(count: playlist.playCount)
                            .padding(7)
                    }
                    Spacer()
                    HStack {
                        Spacer()
                        Image(systemName: "play.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(.black.opacity(0.42), in: Circle())
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 0.5))
                            .padding(7)
                    }
                }
            }
            .shadow(color: .black.opacity(0.08), radius: 8, y: 4)

            Text(playlist.name)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Album Card

struct AlbumCardView: View {
    let album: NCMAlbum

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ArtworkImage(url: album.coverURL, cornerRadius: 14, placeholderIcon: "opticaldisc")
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
                }
                .shadow(color: .black.opacity(0.08), radius: 8, y: 4)

            Text(album.name)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Text(album.artistName)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

// MARK: - Loading & Error States

struct DiscoverLoadingView: View {
    var message: String = "正在加载精彩内容..."

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.regular)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 260)
    }
}

struct DiscoverErrorView: View {
    let message: String
    let retryAction: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text("加载失败")
                .font(.headline)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Button(action: retryAction) {
                Label("重新加载", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(accent, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, minHeight: 260)
    }
}
