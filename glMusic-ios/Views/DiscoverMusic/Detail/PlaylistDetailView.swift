//
//  PlaylistDetailView.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import SwiftData
import SwiftUI
import UIKit

struct PlaylistDetailView: View {
    let playlistId: Int
    var initialTitle: String = "歌单详情"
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

    @Query private var savedPlaylists: [SavedOnlinePlaylist]

    @State private var playlist: NCMPlaylist?
    @State private var tracks: [NCMSong] = []
    @State private var allTrackIds: [Int] = []
    @State private var isLoading = true
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var isDescriptionExpanded = false
    @State private var isReversed = false

    private var displayTracks: [NCMSong] {
        isReversed ? Array(tracks.reversed()) : tracks
    }

    private var summaryText: String {
        let total = allTrackIds.count > tracks.count ? allTrackIds.count : tracks.count
        let minutes = tracks.reduce(0) { $0 + $1.durationMs } / 60_000
        let duration = minutes >= 60 ? "\(minutes / 60) 小时 \(String(format: "%02d", minutes % 60)) 分钟" : "\(minutes) 分钟"
        return "\(total) 首歌曲 · \(duration)"
    }

    private var isSaved: Bool {
        savedPlaylists.contains { $0.playlistId == playlistId }
    }

    private var displayTitle: String {
        playlist?.name ?? initialTitle
    }

    private var displayCoverURL: URL? {
        playlist?.coverLargeURL ?? initialCoverURL
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if isLoading && tracks.isEmpty {
                    DiscoverLoadingView(message: "正在加载歌单曲目...")
                } else if let errorMessage, tracks.isEmpty {
                    DiscoverErrorView(message: errorMessage) {
                        Task { await loadDetail() }
                    }
                } else if tracks.isEmpty {
                    ContentUnavailableView(
                        "暂无歌曲",
                        systemImage: "music.note",
                        description: Text("该歌单暂时没有可展示的曲目")
                    )
                    .padding(.top, 40)
                } else {
                    VStack(spacing: 0) {
                        HStack {
                            Text(summaryText)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Menu {
                                Button {
                                    isReversed = false
                                } label: {
                                    Label("默认顺序", systemImage: isReversed ? "" : "checkmark")
                                }
                                Button {
                                    isReversed = true
                                } label: {
                                    Label("倒序", systemImage: isReversed ? "checkmark" : "")
                                }
                            } label: {
                                Image(systemName: "line.3.horizontal.decrease")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .frame(width: 32, height: 32)
                                    .contentShape(Rectangle())
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 14)
                        .padding(.bottom, 6)

                        ForEach(Array(displayTracks.enumerated()), id: \.element.id) { index, song in
                            SongRowView(
                                song: song,
                                rank: index + 1,
                                showArtwork: true,
                                isCurrent: player.currentSong?.id == song.id,
                                isPlaying: player.isPlaying,
                                cardStyle: true
                            ) {
                                player.play(song: song, in: displayTracks, using: ncmService)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 4)

                            if index < displayTracks.count - 1 {
                                Divider()
                                    .padding(.leading, 104)
                                    .padding(.trailing, 16)
                            }
                        }
                        Spacer().frame(height: 8)
                    }
                    .frostedBackground(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.8)
                    )
                    .shadow(color: .black.opacity(0.05), radius: 12, y: 4)
                    .padding(.horizontal, 16)

                    if tracks.count < allTrackIds.count {
                        Button {
                            Task { await loadMoreTracks() }
                        } label: {
                            HStack(spacing: 8) {
                                if isLoadingMore {
                                    ProgressView().controlSize(.small)
                                }
                                Text(isLoadingMore ? "加载中..." : "加载更多曲目 (\(tracks.count)/\(allTrackIds.count))")
                                    .font(.subheadline.weight(.medium))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .frostedBackground(in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(isLoadingMore)
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                    }

                    Spacer().frame(height: 24)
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
            // 头部区域的渐变毛玻璃：列表穿到这里时逐渐模糊，
            // 卡片和按钮之外的缝隙里也能看到它滑过。
            // 向上延伸盖住状态栏，否则列表会漏到时间那一带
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
        .task(id: playlistId) {
            await loadDetail()
        }
    }

    private var playlistChips: [String] {
        var list: [String] = []
        if let freq = playlist?.updateFrequency, !freq.isEmpty { list.append(freq) }
        list.append(contentsOf: playlist?.tags.prefix(3) ?? [])
        return Array(list.prefix(3))
    }

    private var playlistDescription: String? {
        guard let desc = playlist?.description?.trimmingCharacters(in: .whitespacesAndNewlines),
              !desc.isEmpty else { return nil }
        return desc
    }

    /// 简介放封面右侧窄栏是否放得下：估算右栏总高不超过封面高才放右边，
    /// 放不下就整行放卡片下方（和专辑页一致）。展开简介时也走整行。
    private var descriptionFitsBesideCover: Bool {
        guard let desc = playlistDescription else { return true }
        if isDescriptionExpanded { return false }
        func weightedCount(_ text: String) -> Double {
            text.unicodeScalars.reduce(0) { $0 + ($1.isASCII ? 0.55 : 1.0) }
        }
        let descLines = min(2, max(1, Int(ceil(weightedCount(desc) / 13))))
        var height = 24 + Double(descLines) * 18 + 8
        if let creator = playlist?.creatorName, !creator.isEmpty { height += 28 }
        if !playlistChips.isEmpty { height += 30 }
        return height <= 136
    }

    @ViewBuilder
    private func descriptionButton(_ desc: String) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                isDescriptionExpanded.toggle()
            }
        } label: {
            Text(desc)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(isDescriptionExpanded ? 6 : 2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                ZStack(alignment: .topTrailing) {
                    ArtworkImage(url: displayCoverURL, cornerRadius: 22, placeholderIcon: "music.note.list")
                        .frame(width: 128, height: 128)
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.7)
                        }
                        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)

                    if let playCount = playlist?.playCount, playCount > 0 {
                        PlayCountBadge(count: playCount)
                            .padding(7)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(displayTitle)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    if let creator = playlist?.creatorName, !creator.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "person.wave.2.fill")
                                .font(.system(size: 12))
                            Text(creator)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                    }

                    if !playlistChips.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(playlistChips, id: \.self) { tag in
                                Text(tag)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                            }
                        }
                    }

                    if descriptionFitsBesideCover, let desc = playlistDescription {
                        descriptionButton(desc)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !descriptionFitsBesideCover, let desc = playlistDescription {
                descriptionButton(desc)
            }
        }
        .padding(16)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground).opacity(0.2))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.05), radius: 12, y: 4)
    }

    private var playAllBar: some View {
        HStack(spacing: 12) {
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                player.playAll(displayTracks, using: ncmService)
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
                    Text(isSaved ? "已收藏" : "收藏歌单")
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
                .accessibilityLabel(allDownloaded ? "已全部下载" : "下载歌单歌曲")
            }
        }
    }

    private func loadDetail() async {
        isLoading = true
        errorMessage = nil
        do {
            let result = try await ncmService.fetchPlaylistDetail(id: playlistId)
            playlist = result.playlist
            tracks = result.tracks
            allTrackIds = result.allTrackIds
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func loadMoreTracks() async {
        guard !isLoadingMore else { return }
        let loadedIds = Set(tracks.map(\.id))
        let remainingIds = allTrackIds.filter { !loadedIds.contains($0) }
        let nextBatch = Array(remainingIds.prefix(100))
        guard !nextBatch.isEmpty else { return }

        isLoadingMore = true
        if let moreSongs = try? await ncmService.fetchSongs(ids: nextBatch) {
            let existing = Set(tracks.map(\.id))
            tracks.append(contentsOf: moreSongs.filter { !existing.contains($0.id) })
        }
        isLoadingMore = false
    }

    private func toggleSave() {
        if let existing = savedPlaylists.first(where: { $0.playlistId == playlistId }) {
            modelContext.delete(existing)
        } else {
            let model = playlist ?? NCMPlaylist(dict: [
                "id": playlistId,
                "name": displayTitle,
                "coverImgUrl": initialCoverURL?.absoluteString ?? "",
                "trackCount": tracks.count
            ])
            if let model {
                modelContext.insert(SavedOnlinePlaylist(playlist: model))
            }
        }
        try? modelContext.save()
    }
}

/// 隐藏导航栏返回按钮后，SwiftUI 会连带禁用系统的左边缘右滑返回手势。
/// 这个桥接把手势重新打开（不显示按钮），并保证只在有上一页时才触发，
/// 回到根页面后不会抢首页的横向滑动。
struct InteractivePopGestureEnabler: UIViewControllerRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let viewController = PopGestureViewController()
        let coordinator = context.coordinator
        viewController.onAppear = { navigationController in
            coordinator.attach(to: navigationController)
        }
        return viewController
    }

    func updateUIViewController(_ viewController: UIViewController, context: Context) {
        if let navigationController = viewController.navigationController {
            context.coordinator.attach(to: navigationController)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private weak var navigationController: UINavigationController?

        func attach(to navigationController: UINavigationController) {
            self.navigationController = navigationController
            navigationController.interactivePopGestureRecognizer?.delegate = self
            navigationController.interactivePopGestureRecognizer?.isEnabled = true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }

    private final class PopGestureViewController: UIViewController {
        var onAppear: ((UINavigationController) -> Void)?

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            if let navigationController {
                onAppear?(navigationController)
            }
        }
    }
}
