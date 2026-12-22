//
//  MiniPlayerBar.swift
//  glMusic-ios
//
//  Created by go love on 12/10/26.
//

import NeteaseCloudMusicAPI
import SwiftData
import SwiftUI

struct MiniPlayerBar: View {
    var onOpenNowPlaying: () -> Void = {}
    var onOpenQueue: () -> Void = {}

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    @State private var dragOffset: CGFloat = 0
    @State private var trackViewportWidth: CGFloat = 0
    @State private var isHorizontalDragging: Bool = false
    @State private var isCommittingSwipe: Bool = false

    private enum SwipeDirection {
        case previous
        case next
    }

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    private var isInline: Bool {
        placement == .inline
    }

    private var carouselPageWidth: CGFloat {
        trackViewportWidth > 0 ? trackViewportWidth : 180
    }

    private var carouselStride: CGFloat {
        carouselPageWidth + 16
    }

    var body: some View {
        if let song = player.currentSong {
            Group {
                if isInline {
                    inlineContent(for: song)
                } else {
                    expandedContent(for: song)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                onOpenNowPlaying()
            }
            .gesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { value in
                        guard !isCommittingSwipe else { return }
                        if !isHorizontalDragging {
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            isHorizontalDragging = true
                        }
                        let tx = value.translation.width
                        let stride = carouselStride
                        if tx > 0 {
                            if player.previousSong != nil {
                                dragOffset = min(stride, tx)
                            } else {
                                dragOffset = min(40, tx * 0.22)
                            }
                        } else if tx < 0 {
                            if player.nextSong != nil {
                                dragOffset = max(-stride, tx)
                            } else {
                                dragOffset = max(-40, tx * 0.22)
                            }
                        } else {
                            dragOffset = 0
                        }
                    }
                    .onEnded { value in
                        guard !isCommittingSwipe else { return }
                        let wasHorizontal = isHorizontalDragging
                        isHorizontalDragging = false
                        guard wasHorizontal else { return }

                        let tx = value.translation.width
                        let predictedTx = value.predictedEndTranslation.width
                        let distanceThreshold = min(carouselPageWidth * 0.32, 68)
                        let predictedThreshold = carouselPageWidth * 0.55

                        if player.nextSong != nil && (tx < -distanceThreshold || predictedTx < -predictedThreshold) {
                            commitSwipe(direction: .next)
                        } else if player.previousSong != nil && (tx > distanceThreshold || predictedTx > predictedThreshold) {
                            commitSwipe(direction: .previous)
                        } else {
                            withAnimation(.spring(duration: 0.28, bounce: 0.15)) {
                                dragOffset = 0
                            }
                        }
                    }
            )
            .onChange(of: player.currentSong?.id) { _, _ in
                if !isCommittingSwipe && dragOffset != 0 {
                    dragOffset = 0
                    isHorizontalDragging = false
                }
            }
        }
    }

    private func commitSwipe(direction: SwipeDirection) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isCommittingSwipe = true
        let targetOffset = direction == .next ? -carouselStride : carouselStride

        withAnimation(.spring(duration: 0.24, bounce: 0.0)) {
            dragOffset = targetOffset
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                switch direction {
                case .next:
                    player.playNext(using: ncmService)
                case .previous:
                    player.playPrevious(using: ncmService, restartIfPastThreshold: false)
                }
                dragOffset = 0
                isCommittingSwipe = false
            }
        }
    }

    private func inlineContent(for song: NCMSong) -> some View {
        HStack(spacing: 8) {
            ArtworkImage(
                url: song.coverURL,
                localData: song.localArtworkData,
                localCacheKey: song.localTrackUUID?.uuidString,
                cornerRadius: 6
            )
            .frame(width: 28, height: 28)

            trackCarousel(for: song, inline: true)

            playPauseButton(size: .subheadline)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func expandedContent(for song: NCMSong) -> some View {
        HStack(spacing: 12) {
            ArtworkImage(
                url: song.coverURL,
                localData: song.localArtworkData,
                localCacheKey: song.localTrackUUID?.uuidString,
                cornerRadius: 9
            )
            .frame(width: 40, height: 40)
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
            }
            .shadow(color: .black.opacity(0.12), radius: 4, y: 2)

            trackCarousel(for: song, inline: false)

            playPauseButton(size: .title3)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                player.playNext(using: ncmService)
            } label: {
                Image(systemName: "forward.fill")
                    .font(.subheadline)
                    .foregroundStyle(player.canGoNext ? Color.primary : Color.secondary.opacity(0.45))
                    .frame(width: 30, height: 32)
            }
            .buttonStyle(.plain)
            .disabled(!player.canGoNext)
            .accessibilityLabel("下一首")

            Button {
                onOpenQueue()
            } label: {
                Image(systemName: "list.bullet")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("播放队列")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(accent)
                        .frame(width: max(0, proxy.size.width * player.progress))
                }
            }
            .frame(height: 2.5)
            .padding(.horizontal, 14)
            .padding(.bottom, 2)
        }
    }

    private func trackCarousel(for song: NCMSong, inline: Bool) -> some View {
        let slotWidth: CGFloat? = trackViewportWidth > 0 ? trackViewportWidth : nil

        return ZStack(alignment: .leading) {
            if let prev = player.previousSong {
                carouselSlot(for: prev, inline: inline, isCurrent: false)
                    .frame(width: slotWidth, alignment: .leading)
                    .offset(x: -carouselStride + dragOffset)
                    .opacity(dragOffset > 0 ? 1 : 0)
            }

            carouselSlot(for: song, inline: inline, isCurrent: true)
                .frame(width: slotWidth, alignment: .leading)
                .offset(x: dragOffset)

            if let next = player.nextSong {
                carouselSlot(for: next, inline: inline, isCurrent: false)
                    .frame(width: slotWidth, alignment: .leading)
                    .offset(x: carouselStride + dragOffset)
                    .opacity(dragOffset < 0 ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            if width > 0 {
                trackViewportWidth = width
            }
        }
        .clipped()
    }

    @ViewBuilder
    private func carouselSlot(for song: NCMSong, inline: Bool, isCurrent: Bool) -> some View {
        if inline {
            inlineTrackInfo(for: song)
        } else {
            expandedTrackInfo(for: song, isCurrent: isCurrent)
        }
    }

    private func inlineTrackInfo(for song: NCMSong) -> some View {
        Text(song.name)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
    }

    private func expandedTrackInfo(for song: NCMSong, isCurrent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(song.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)

            if isCurrent, let status = player.statusMessage, !status.isEmpty {
                Text(status)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            } else if isCurrent, player.isBuffering {
                Text("正在缓冲...")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if isCurrent, let sourceLabel = player.currentPlaySourceLabel {
                HStack(spacing: 4) {
                    artistNameButton(for: song, isCurrent: isCurrent, color: player.isPlayingTrial ? Color.orange : Color.teal)
                    Text("· \(sourceLabel)")
                        .font(.caption)
                        .foregroundStyle(player.isPlayingTrial ? Color.orange : Color.teal)
                        .lineLimit(1)
                }
            } else {
                artistNameButton(for: song, isCurrent: isCurrent, color: .secondary)
            }
        }
    }

    /// 播放条里的歌手名可点，跳到当前标签页的歌手详情
    @ViewBuilder
    private func artistNameButton(for song: NCMSong, isCurrent: Bool, color: Color) -> some View {
        if isCurrent, let router, let artistId = song.primaryArtistId {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                router.push(.artist(id: artistId, name: song.artistsText, avatarURL: nil))
            } label: {
                Text(song.artistsText)
                    .font(.caption)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看歌手 \(song.artistsText)")
        } else {
            Text(song.artistsText)
                .font(.caption)
                .foregroundStyle(color)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func playPauseButton(size: Font) -> some View {
        if player.isLoading || player.isBuffering {
            ProgressView()
                .controlSize(.small)
                .frame(width: 32, height: 32)
        } else {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                player.togglePlayPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(size)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.isPlaying ? "暂停" : "播放")
        }
    }
}

// MARK: - Now Playing Sheet

struct NowPlayingSheet: View {
    private enum DisplayPage: Equatable {
        case artwork
        case lyrics
    }

    private enum TrackSwipeDirection {
        case previous
        case next
    }

    private struct LyricsControlsAutoHideKey: Equatable {
        let isLyricsPage: Bool
        let isPlaying: Bool
        let areControlsVisible: Bool
        let isInteracting: Bool
        let resetNonce: Int

        var shouldSchedule: Bool {
            isLyricsPage && isPlaying && areControlsVisible && !isInteracting
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var modelContext
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?
    @Environment(SongDownloadManager.self) private var downloadManager: SongDownloadManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    @Query(filter: #Predicate<CustomPlaylist> { $0.isFavorites })
    private var favoritePlaylists: [CustomPlaylist]

    @State private var displayPage: DisplayPage = .artwork
    @State private var areLyricsControlsVisible = true
    @State private var lyricsControlsResetNonce = 0
    @State private var lyricPayload: NCMLyricPayload = .empty
    @State private var isLoadingLyric = false
    // Anchor for karaoke interpolation: player.currentTime updates at 4 Hz;
    // between updates the active line estimates from this anchor so the
    // per-character highlight sweeps smoothly (2026-12-21).
    @State private var lyricAnchorTime: TimeInterval = 0
    @State private var lyricAnchorDate: Date = .now
    @State private var loadedSongId: Int?

    @State private var isDraggingSlider = false
    @State private var sliderValue: Double = 0
    @State private var lyricsSeekScrollNonce = 0
    @State private var isUserScrollingLyrics = false
    @State private var resumeScrollTask: Task<Void, Never>?

    @State private var showAddToPlaylist = false
    @State private var showQueueSheet = false
    @State private var showAccountSheet = false
    @State private var dismissDragOffset: CGFloat = 0
    @State private var trackSwipeOffset: CGFloat = 0
    @State private var isCommittingTrackSwipe = false
    @State private var topHeaderViewportWidth: CGFloat = 0
    @State private var lyricsHeaderViewportWidth: CGFloat = 0

    private var lyricsControlsAutoHideKey: LyricsControlsAutoHideKey {
        LyricsControlsAutoHideKey(
            isLyricsPage: displayPage == .lyrics,
            isPlaying: player.isPlaying,
            areControlsVisible: areLyricsControlsVisible,
            isInteracting: isDraggingSlider || showQueueSheet,
            resetNonce: lyricsControlsResetNonce
        )
    }

    private var activeLyricTime: TimeInterval {
        if isDraggingSlider && player.duration > 0 {
            return player.duration * sliderValue
        }
        return player.currentTime
    }

    private var activeLyricIndex: Int? {
        guard lyricPayload.isTimeSynced else { return nil }
        return NCMLyricParser.activeLineIndex(at: activeLyricTime, in: lyricPayload.lines)
    }

    private struct LyricPreviewItem: Identifiable {
        let line: NCMLyricLine
        let isActive: Bool
        var id: Int { line.id }
    }

    private var currentLyricPreviewLines: [LyricPreviewItem] {
        let lines = lyricPayload.lines
        guard !lines.isEmpty else { return [] }
        let highlightedIdx: Int
        if let active = activeLyricIndex, lines.indices.contains(active) {
            highlightedIdx = active
        } else {
            highlightedIdx = 0
        }

        let startIdx: Int
        let endIdx: Int
        if lines.count <= 3 {
            startIdx = 0
            endIdx = lines.count - 1
        } else if highlightedIdx == 0 {
            startIdx = 0
            endIdx = 2
        } else if highlightedIdx >= lines.count - 1 {
            startIdx = lines.count - 3
            endIdx = lines.count - 1
        } else {
            startIdx = highlightedIdx - 1
            endIdx = highlightedIdx + 1
        }

        return (startIdx...endIdx).map { index in
            LyricPreviewItem(line: lines[index], isActive: index == highlightedIdx)
        }
    }

    private func isFavorited(_ song: NCMSong) -> Bool {
        guard let fav = favoritePlaylists.first else { return false }
        return fav.songs.contains { $0.songId == song.id }
    }

    var body: some View {
        Group {
            if let song = player.currentSong {
                GeometryReader { geo in
                    ZStack {
                        if displayPage == .artwork {
                            VStack(spacing: 0) {
                                topHeaderBar(for: song, pageStride: geo.size.width)
                                    .padding(.horizontal, 20)
                                    .padding(.top, 6)
                                    .padding(.bottom, 4)

                                artworkStage(for: song, availableSize: geo.size)

                                controlsSection(for: song)
                                    .padding(.horizontal, 24)
                                    .padding(.bottom, 14)
                            }
                            .transition(.opacity)
                        } else {
                            fullLyricsStage(for: song, availableSize: geo.size)
                                .transition(.opacity)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .animation(.easeInOut(duration: 0.28), value: displayPage)
                }
                .background {
                    atmosphericBackground(for: song)
                }
                .clipWhenDragging(offset: dismissDragOffset)
                .offset(y: max(0, dismissDragOffset))
                .preferredColorScheme(.dark)
                .task(id: song.id) {
                    await loadLyrics(for: song)
                }
                .task(id: lyricsControlsAutoHideKey) {
                    guard lyricsControlsAutoHideKey.shouldSchedule else { return }
                    try? await Task.sleep(for: .seconds(5))
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeInOut(duration: 0.35)) {
                        areLyricsControlsVisible = false
                    }
                }
                .onChange(of: player.isPlaying) { _, isPlaying in
                    guard displayPage == .lyrics else { return }
                    if !isPlaying {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            areLyricsControlsVisible = true
                        }
                    }
                }
                .onChange(of: song.id) { _, _ in
                    if !isCommittingTrackSwipe && trackSwipeOffset != 0 {
                        trackSwipeOffset = 0
                    }
                    guard displayPage == .lyrics else { return }
                    lyricsControlsResetNonce &+= 1
                }
                .onDisappear {
                    resumeScrollTask?.cancel()
                }
                .sheet(isPresented: $showAddToPlaylist) {
                    AddToPlaylistSheet(song: song)
                }
                .sheet(isPresented: $showQueueSheet) {
                    PlaybackQueueSheet()
                }
                .sheet(isPresented: $showAccountSheet) {
                    AccountAndUnblockSheet()
                }
            } else {
                NavigationStack {
                    ContentUnavailableView("当前没有播放中的歌曲", systemImage: "music.note")
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("关闭") { dismiss() }
                            }
                        }
                }
            }
        }
    }

    // MARK: - Top Header & Stages

    private func handleTrackSwipeChanged(_ translationX: CGFloat, pageStride: CGFloat) {
        guard !isCommittingTrackSwipe, pageStride > 0 else { return }
        if translationX > 0 {
            if player.previousSong != nil {
                trackSwipeOffset = min(pageStride, translationX)
            } else {
                trackSwipeOffset = min(64, translationX * 0.25)
            }
        } else if translationX < 0 {
            if player.nextSong != nil {
                trackSwipeOffset = max(-pageStride, translationX)
            } else {
                trackSwipeOffset = max(-64, translationX * 0.25)
            }
        } else {
            trackSwipeOffset = 0
        }
    }

    private func handleTrackSwipeEnded(translationX: CGFloat, velocityX: CGFloat, pageStride: CGFloat) {
        guard !isCommittingTrackSwipe, pageStride > 0 else { return }
        if player.nextSong != nil && (translationX < -pageStride * 0.28 || (translationX < -24 && velocityX < -420)) {
            commitTrackSwipe(direction: .next, pageStride: pageStride)
        } else if player.previousSong != nil && (translationX > pageStride * 0.28 || (translationX > 24 && velocityX > 420)) {
            commitTrackSwipe(direction: .previous, pageStride: pageStride)
        } else {
            withAnimation(.spring(duration: 0.30, bounce: 0.14)) {
                trackSwipeOffset = 0
            }
        }
    }

    private func commitTrackSwipe(direction: TrackSwipeDirection, pageStride: CGFloat) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isCommittingTrackSwipe = true
        let targetOffset = direction == .next ? -pageStride : pageStride

        withAnimation(.spring(duration: 0.28, bounce: 0.0)) {
            trackSwipeOffset = targetOffset
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                switch direction {
                case .next:
                    player.playNext(using: ncmService)
                case .previous:
                    player.playPrevious(using: ncmService, restartIfPastThreshold: false)
                }
                trackSwipeOffset = 0
                isCommittingTrackSwipe = false
            }
        }
    }

    private func trackSwipeGesture(pageStride: CGFloat) -> HorizontalTrackSwipePanGesture {
        HorizontalTrackSwipePanGesture(
            isEnabled: !isDraggingSlider && dismissDragOffset == 0 && !isCommittingTrackSwipe,
            onChanged: { translationX in
                handleTrackSwipeChanged(translationX, pageStride: pageStride)
            },
            onEnded: { translationX, velocityX in
                handleTrackSwipeEnded(translationX: translationX, velocityX: velocityX, pageStride: pageStride)
            }
        )
    }

    private func syncedHeaderCarousel(
        for song: NCMSong,
        swipeFraction: CGFloat,
        viewportWidth: Binding<CGFloat>,
        showSourceBadge: Bool
    ) -> some View {
        let resolvedWidth = viewportWidth.wrappedValue > 0 ? viewportWidth.wrappedValue : 200
        let headerStride = resolvedWidth + 20
        let slotWidth: CGFloat? = viewportWidth.wrappedValue > 0 ? viewportWidth.wrappedValue : nil
        let horizontalShift = swipeFraction * headerStride

        return ZStack(alignment: .top) {
            if let prev = player.previousSong {
                headerTitleContent(for: prev, isCurrent: false, showSourceBadge: showSourceBadge)
                    .frame(width: slotWidth, alignment: .center)
                    .offset(x: -headerStride + horizontalShift)
                    .opacity(swipeFraction > 0 ? 1 : 0)
            }

            headerTitleContent(for: song, isCurrent: true, showSourceBadge: showSourceBadge)
                .frame(width: slotWidth, alignment: .center)
                .offset(x: horizontalShift)

            if let next = player.nextSong {
                headerTitleContent(for: next, isCurrent: false, showSourceBadge: showSourceBadge)
                    .frame(width: slotWidth, alignment: .center)
                    .offset(x: headerStride + horizontalShift)
                    .opacity(swipeFraction < 0 ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            if width > 0 {
                viewportWidth.wrappedValue = width
            }
        }
        .clipped()
    }

    private func openArtistPage(for song: NCMSong) {
        guard let router, let artistId = song.primaryArtistId else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        dismiss()
        router.push(.artist(id: artistId, name: song.artistsText, avatarURL: nil))
    }

    private func headerTitleContent(for targetSong: NCMSong, isCurrent: Bool, showSourceBadge: Bool) -> some View {
        VStack(spacing: 3) {
            Text(targetSong.name)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)

            // 歌手名可点进歌手页（歌曲页和歌词页共用这个头部）
            if isCurrent, router != nil, targetSong.primaryArtistId != nil {
                Button {
                    openArtistPage(for: targetSong)
                } label: {
                    HStack(spacing: 2) {
                        Text(targetSong.artistsText)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.76))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看歌手 \(targetSong.artistsText)")
            } else {
                Text(targetSong.artistsText)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.76))
                    .lineLimit(1)
            }

            if isCurrent, showSourceBadge, let sourceLabel = player.currentPlaySourceLabel {
                Text(sourceLabel)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(player.isPlayingTrial ? Color.orange : Color.teal)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(
                        (player.isPlayingTrial ? Color.orange : Color.teal).opacity(0.18),
                        in: Capsule()
                    )
                    .lineLimit(1)
                    .padding(.top, 2)
            }
        }
    }

    private func topHeaderBar(for song: NCMSong, pageStride: CGFloat) -> some View {
        let swipeFraction = pageStride > 0 ? trackSwipeOffset / pageStride : 0

        return VStack(spacing: 10) {
            Capsule()
                .fill(Color.white.opacity(0.32))
                .frame(width: 38, height: 5)
                .padding(.top, 4)

            ZStack(alignment: .top) {
                syncedHeaderCarousel(
                    for: song,
                    swipeFraction: swipeFraction,
                    viewportWidth: $topHeaderViewportWidth,
                    showSourceBadge: true
                )
                .padding(.horizontal, 78)

                HStack {
                    qualityMenu(for: song)
                    Spacer()
                }
                .padding(.top, 4)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DownwardDismissPanGesture(
                onChanged: { offset in
                    dismissDragOffset = offset
                },
                onEnded: { shouldDismiss in
                    if shouldDismiss {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        dismiss()
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                            dismissDragOffset = 0
                        }
                    }
                }
            )
        )
        .gesture(trackSwipeGesture(pageStride: pageStride))
    }

    private func atmosphericBackground(for song: NCMSong) -> some View {
        let isLyrics = displayPage == .lyrics
        return GeometryReader { geo in
            ZStack {
                Color(red: 0.09, green: 0.09, blue: 0.13)

                ArtworkImage(
                    url: song.artworkLargeURL ?? song.coverURL,
                    localData: song.localArtworkData,
                    localCacheKey: song.localTrackUUID?.uuidString,
                    cornerRadius: 0
                )
                .frame(width: geo.size.width * 1.4, height: geo.size.height * 1.2)
                .blur(radius: 85)
                .saturation(isLyrics ? 1.25 : 1.45)
                .opacity(isLyrics ? 0.78 : 0.68)

                ArtworkImage(
                    url: song.artworkLargeURL ?? song.coverURL,
                    localData: song.localArtworkData,
                    localCacheKey: song.localTrackUUID?.uuidString,
                    cornerRadius: 0
                )
                .frame(width: geo.size.width * 1.0, height: geo.size.height * 0.7)
                .offset(x: -geo.size.width * 0.12, y: -geo.size.height * 0.14)
                .blur(radius: 65)
                .saturation(isLyrics ? 1.35 : 1.55)
                .opacity(0.36)

                LinearGradient(
                    colors: isLyrics
                        ? [
                            Color.black.opacity(0.14),
                            Color.black.opacity(0.18),
                            Color.black.opacity(0.28)
                        ]
                        : [
                            Color.black.opacity(0.18),
                            Color.black.opacity(0.24),
                            Color.black.opacity(0.48)
                        ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .animation(.easeInOut(duration: 0.35), value: isLyrics)
        }
        .ignoresSafeArea(.all)
    }

    @ViewBuilder
    private func artworkCoverCard(
        for targetSong: NCMSong,
        side: CGFloat,
        scale: CGFloat,
        opacity: Double,
        isCurrent: Bool
    ) -> some View {
        let baseCard = ArtworkImage(
            url: targetSong.artworkLargeURL ?? targetSong.coverURL,
            localData: targetSong.localArtworkData,
            localCacheKey: targetSong.localTrackUUID?.uuidString,
            cornerRadius: 20
        )
        .frame(width: side, height: side)
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
        }
        .scaleEffect(scale)
        .shadow(
            color: .black.opacity(isCurrent && player.isPlaying ? 0.42 : 0.24),
            radius: isCurrent && player.isPlaying ? 26 : 14,
            y: 12
        )
        .opacity(opacity)

        if isCurrent {
            baseCard
                .animation(.spring(response: 0.45, dampingFraction: 0.76), value: player.isPlaying)
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .onTapGesture {
                    openLyricsPage()
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("查看歌词")
        } else {
            baseCard
                .allowsHitTesting(false)
        }
    }

    private func artworkStage(for song: NCMSong, availableSize: CGSize) -> some View {
        let coverSide = max(168, min(availableSize.width * 0.78, availableSize.height * 0.44, 326))
        let pageStride = max(availableSize.width, 1)
        let swipeFraction = trackSwipeOffset / pageStride
        let swipeProgress = min(abs(swipeFraction), 1.0)
        let baseScale: CGFloat = player.isPlaying ? 1.0 : 0.90

        return VStack(spacing: 22) {
            Spacer(minLength: 4)

            ZStack {
                if let prev = player.previousSong {
                    artworkCoverCard(
                        for: prev,
                        side: coverSide,
                        scale: baseScale * (0.94 + 0.06 * swipeProgress),
                        opacity: trackSwipeOffset > 0 ? (0.85 + 0.15 * swipeProgress) : 0,
                        isCurrent: false
                    )
                    .offset(x: -pageStride + trackSwipeOffset)
                }

                artworkCoverCard(
                    for: song,
                    side: coverSide,
                    scale: baseScale * (1.0 - 0.06 * swipeProgress),
                    opacity: 1.0 - 0.15 * swipeProgress,
                    isCurrent: true
                )
                .offset(x: trackSwipeOffset)

                if let next = player.nextSong {
                    artworkCoverCard(
                        for: next,
                        side: coverSide,
                        scale: baseScale * (0.94 + 0.06 * swipeProgress),
                        opacity: trackSwipeOffset < 0 ? (0.85 + 0.15 * swipeProgress) : 0,
                        isCurrent: false
                    )
                    .offset(x: pageStride + trackSwipeOffset)
                }
            }
            .frame(width: availableSize.width, height: coverSide)

            Group {
                if let status = player.statusMessage, !status.isEmpty {
                    VStack(spacing: 6) {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)

                        Button {
                            showAccountSheet = true
                        } label: {
                            Label("账号登录 / 音源解锁", systemImage: "key.fill")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.15), in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                } else if !currentLyricPreviewLines.isEmpty {
                    Button {
                        openLyricsPage()
                    } label: {
                        VStack(spacing: 6) {
                            ForEach(currentLyricPreviewLines) { item in
                                Text(item.line.text)
                                    .font(.system(size: item.isActive ? 16 : 14, weight: item.isActive ? .semibold : .regular))
                                    .foregroundStyle(Color.white.opacity(item.isActive ? 0.96 : 0.52))
                                    .multilineTextAlignment(.center)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                        .animation(.easeInOut(duration: 0.25), value: activeLyricIndex)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 28)
                } else if isLoadingLyric {
                    Text("正在获取歌词...")
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.45))
                }
            }
            .opacity(1.0 - min(swipeProgress * 1.35, 1.0))

            HStack(spacing: 12) {
                Button {
                    toggleFavorite(song)
                } label: {
                    Image(systemName: isFavorited(song) ? "heart.fill" : "heart")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(isFavorited(song) ? accent : Color.white.opacity(0.82))
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.12), in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFavorited(song) ? "取消喜欢" : "喜欢")

                Spacer()

                if let downloadManager, !song.isLocal {
                    nowPlayingDownloadButton(for: song, manager: downloadManager)
                }

                Button {
                    showAddToPlaylist = true
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.82))
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("加入歌单")
            }
            .padding(.horizontal, 26)

            Spacer(minLength: 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(
            DownwardDismissPanGesture(
                onChanged: { offset in
                    dismissDragOffset = offset
                },
                onEnded: { shouldDismiss in
                    if shouldDismiss {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        dismiss()
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                            dismissDragOffset = 0
                        }
                    }
                }
            )
        )
        .gesture(trackSwipeGesture(pageStride: pageStride))
    }

    private func fullLyricsStage(for song: NCMSong, availableSize: CGSize) -> some View {
        let scrollMargin = max(120, availableSize.height * 0.26)
        let pageStride = max(availableSize.width, 1)
        let swipeFraction = trackSwipeOffset / pageStride
        let swipeProgress = min(abs(swipeFraction), 1.0)

        return ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                syncedHeaderCarousel(
                    for: song,
                    swipeFraction: swipeFraction,
                    viewportWidth: $lyricsHeaderViewportWidth,
                    showSourceBadge: false
                )
                .padding(.horizontal, 28)
                .padding(.top, 14)
                .padding(.bottom, 10)
                .contentShape(Rectangle())
                .onTapGesture {
                    handleLyricsSurfaceTap()
                }
                .gesture(
                    DownwardDismissPanGesture(
                        onChanged: { offset in
                            dismissDragOffset = offset
                        },
                        onEnded: { shouldDismiss in
                            if shouldDismiss {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                dismiss()
                            } else {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                    dismissDragOffset = 0
                                }
                            }
                        }
                    )
                )

                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        if isLoadingLyric {
                            ProgressView("加载歌词...")
                                .tint(.white)
                                .foregroundStyle(Color.white.opacity(0.75))
                                .font(.caption)
                                .frame(maxWidth: .infinity, minHeight: availableSize.height * 0.55)
                        } else if lyricPayload.lines.isEmpty {
                            ContentUnavailableView(
                                "暂无歌词",
                                systemImage: "quote.bubble",
                                description: Text("纯音乐或未收录歌词")
                            )
                            .frame(maxWidth: .infinity, minHeight: availableSize.height * 0.55)
                        } else {
                            VStack(alignment: .center, spacing: 24) {
                                ForEach(lyricPayload.lines) { line in
                                    let isActive = activeLyricIndex == line.id
                                    let opacity = lyricLineOpacity(for: line.id)

                                    VStack(alignment: .center, spacing: 6) {
                                        if isActive, line.words != nil {
                                            karaokeLineText(line)
                                        } else {
                                            Text(line.text)
                                                .font(.system(size: isActive ? 23 : 18, weight: isActive ? .bold : .medium))
                                                .foregroundStyle(Color.white.opacity(opacity))
                                                .multilineTextAlignment(.center)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }

                                        if let translation = line.translation, !translation.isEmpty {
                                            Text(translation)
                                                .font(.system(size: isActive ? 14 : 13, weight: isActive ? .medium : .regular))
                                                .foregroundStyle(Color.white.opacity(isActive ? 0.82 : opacity * 0.78))
                                                .multilineTextAlignment(.center)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .padding(.horizontal, 28)
                                    .scaleEffect(isActive ? 1.0 : 0.96, anchor: .center)
                                    .animation(.spring(response: 0.34, dampingFraction: 0.86), value: activeLyricIndex)
                                    .id(line.id)
                                }
                            }
                            .padding(.vertical, 16)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        handleLyricsSurfaceTap()
                    }
                    .contentMargins(.vertical, scrollMargin, for: .scrollContent)
                    .mask(
                        LinearGradient(
                            stops: areLyricsControlsVisible
                                ? [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .black, location: 0.08),
                                    .init(color: .black, location: 0.72),
                                    .init(color: .clear, location: 0.84)
                                ]
                                : [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .black, location: 0.08),
                                    .init(color: .black, location: 0.88),
                                    .init(color: .clear, location: 1.0)
                                ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .animation(.easeInOut(duration: 0.32), value: areLyricsControlsVisible)
                    .onScrollPhaseChange { _, newPhase in
                        switch newPhase {
                        case .tracking, .interacting, .decelerating:
                            isUserScrollingLyrics = true
                            resumeScrollTask?.cancel()
                        case .idle:
                            guard isUserScrollingLyrics else { return }
                            resumeScrollTask?.cancel()
                            resumeScrollTask = Task {
                                try? await Task.sleep(for: .seconds(3))
                                if !Task.isCancelled {
                                    isUserScrollingLyrics = false
                                }
                            }
                        case .animating:
                            break
                        @unknown default:
                            break
                        }
                    }
                    .onChange(of: activeLyricIndex) { _, newIndex in
                        guard !isUserScrollingLyrics else { return }
                        guard let targetId = newIndex ?? lyricPayload.lines.first?.id else { return }
                        withAnimation(.easeInOut(duration: isDraggingSlider ? 0.16 : 0.35)) {
                            proxy.scrollTo(targetId, anchor: .center)
                        }
                    }
                    .onChange(of: lyricsSeekScrollNonce) { _, _ in
                        guard let targetId = activeLyricIndex ?? lyricPayload.lines.first?.id else { return }
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo(targetId, anchor: .center)
                        }
                    }
                    .onChange(of: lyricPayload) { _, payload in
                        guard !payload.lines.isEmpty else { return }
                        let targetId = activeLyricIndex ?? payload.lines.first?.id
                        if let targetId {
                            proxy.scrollTo(targetId, anchor: .center)
                        }
                    }
                    .onAppear {
                        if let targetId = activeLyricIndex ?? lyricPayload.lines.first?.id {
                            proxy.scrollTo(targetId, anchor: .center)
                        }
                    }
                }
                .offset(x: trackSwipeOffset * 0.35)
                .opacity(1.0 - min(swipeProgress * 0.85, 0.85))
            }
            .gesture(trackSwipeGesture(pageStride: pageStride))

            playbackControlsBar(isLyricsContext: true)
                .padding(.horizontal, 26)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .contentShape(Rectangle())
                .onTapGesture {
                    bumpLyricsControlsActivity()
                }
                .opacity(areLyricsControlsVisible ? 1 : 0)
                .offset(y: areLyricsControlsVisible ? 0 : 18)
                .allowsHitTesting(areLyricsControlsVisible)
                .animation(.easeInOut(duration: 0.32), value: areLyricsControlsVisible)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // Karaoke sweep for the active line (2026-12-21): dim base text with a
    // bright copy revealed by a feathered gradient mask whose front follows
    // playback progress through the line. Only this line re-renders per
    // frame (TimelineView at 30 fps); the rest of the list stays static,
    // so CPU cost is negligible. Progress is extrapolated from the last
    // audio-clock anchor (player.currentTime updates at 4 Hz) instead of
    // accumulating a UI timer, so it cannot drift from the audio.
    private func karaokeLineText(_ line: NCMLyricLine) -> some View {
        let lines = lyricPayload.lines
        let start = line.time ?? 0
        let end: TimeInterval = {
            // Cap line duration by character count: the gap before the next
            // line is usually a pause, and sweeping through it makes the
            // highlight lag behind the voice (2026-12-21).
            let sungEstimate = max(1.2, Double(line.text.count) * 0.32)
            if lines.indices.contains(line.id + 1), let next = lines[line.id + 1].time {
                return start + min(max(next - start, 0.5), sungEstimate)
            }
            return start + sungEstimate
        }()
        return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !player.isPlaying)) { context in
            let estimated: TimeInterval = {
                if isDraggingSlider { return activeLyricTime }
                guard player.isPlaying else { return player.currentTime }
                let drift = context.date.timeIntervalSince(lyricAnchorDate)
                // Small lead compensates observer/render latency so the
                // highlight does not trail the voice.
                return lyricAnchorTime + min(max(drift, 0), 0.6) + 0.15
            }()
            let progress: Double = {
                // Per-word timing (yrc): the sweep front stops during pauses
                // and follows the actual singing instead of linear time.
                if let words = line.words, !words.isEmpty {
                    let totalChars = max(words.reduce(0) { $0 + $1.text.count }, 1)
                    var sung = 0.0
                    for word in words {
                        if estimated >= word.start + word.duration {
                            sung += Double(word.text.count)
                        } else if estimated > word.start, word.duration > 0 {
                            sung += Double(word.text.count) * (estimated - word.start) / word.duration
                            break
                        } else {
                            break
                        }
                    }
                    return min(max(sung / Double(totalChars), 0), 1)
                }
                return min(max((estimated - start) / (end - start), 0), 1)
            }()
            Text(line.text)
                .font(.system(size: 23, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.38))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .overlay {
                    Text(line.text)
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(Color.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .mask {
                            GeometryReader { geo in
                                LinearGradient(
                                    stops: [
                                        .init(color: .black, location: 0),
                                        .init(color: .black, location: max(progress - 0.04, 0)),
                                        .init(color: .clear, location: min(progress + 0.02, 1))
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                .frame(width: geo.size.width, height: geo.size.height)
                            }
                        }
                }
        }
        .onChange(of: player.currentTime) { _, newValue in
            lyricAnchorTime = newValue
            lyricAnchorDate = .now
        }
    }

    private func lyricLineOpacity(for lineIndex: Int) -> Double {
        guard let activeIndex = activeLyricIndex else {
            return 0.85
        }
        switch abs(lineIndex - activeIndex) {
        case 0: return 1.0
        case 1: return 0.72
        case 2: return 0.56
        case 3: return 0.44
        case 4: return 0.34
        default: return 0.25
        }
    }

    private func playbackControlsBar(isLyricsContext: Bool) -> some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                LyricsProgressBar(
                    progress: isDraggingSlider ? sliderValue : player.progress,
                    isDragging: $isDraggingSlider,
                    onChanged: { newValue in
                        if isLyricsContext && isUserScrollingLyrics {
                            isUserScrollingLyrics = false
                            resumeScrollTask?.cancel()
                        }
                        sliderValue = newValue
                    },
                    onEnded: { finalValue in
                        if isLyricsContext {
                            isUserScrollingLyrics = false
                            resumeScrollTask?.cancel()
                            lyricsSeekScrollNonce &+= 1
                            bumpLyricsControlsActivity()
                        }
                        player.seek(to: finalValue)
                    }
                )

                HStack {
                    Text(NCMFormatters.formatSeconds(isDraggingSlider ? player.duration * sliderValue : player.currentTime))
                    Spacer()
                    Text(NCMFormatters.formatSeconds(player.duration))
                }
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.78))
            }

            HStack {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    player.cyclePlaybackMode()
                    if isLyricsContext { bumpLyricsControlsActivity() }
                } label: {
                    Image(systemName: player.playbackMode.systemImage)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(player.playbackMode.title)

                Spacer()

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    player.playPrevious(using: ncmService)
                    if isLyricsContext { bumpLyricsControlsActivity() }
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(player.canGoPrevious ? Color.white : Color.white.opacity(0.35))
                        .frame(width: 48, height: 48)
                }
                .disabled(!player.canGoPrevious)
                .accessibilityLabel("上一首")

                Spacer()

                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    player.togglePlayPause()
                    if isLyricsContext { bumpLyricsControlsActivity() }
                } label: {
                    Group {
                        if player.isLoading || player.isBuffering {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(1.1)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 36, weight: .bold))
                                .foregroundStyle(.white)
                                .offset(x: player.isPlaying ? 0 : 2)
                        }
                    }
                    .frame(width: 56, height: 56)
                }
                .accessibilityLabel(player.isPlaying ? "暂停" : "播放")

                Spacer()

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    player.playNext(using: ncmService)
                    if isLyricsContext { bumpLyricsControlsActivity() }
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(player.canGoNext ? Color.white : Color.white.opacity(0.35))
                        .frame(width: 48, height: 48)
                }
                .disabled(!player.canGoNext)
                .accessibilityLabel("下一首")

                Spacer()

                Button {
                    if isLyricsContext { bumpLyricsControlsActivity() }
                    showQueueSheet = true
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("播放队列")
            }
            .buttonStyle(.plain)
        }
    }

    private func openLyricsPage() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isUserScrollingLyrics = false
        areLyricsControlsVisible = true
        lyricsControlsResetNonce &+= 1
        withAnimation(.easeInOut(duration: 0.28)) {
            displayPage = .lyrics
        }
    }

    private func handleLyricsSurfaceTap() {
        if !areLyricsControlsVisible {
            withAnimation(.easeInOut(duration: 0.28)) {
                areLyricsControlsVisible = true
            }
            lyricsControlsResetNonce &+= 1
        } else {
            resumeScrollTask?.cancel()
            withAnimation(.easeInOut(duration: 0.28)) {
                displayPage = .artwork
            }
        }
    }

    private func bumpLyricsControlsActivity() {
        if !areLyricsControlsVisible {
            withAnimation(.easeInOut(duration: 0.25)) {
                areLyricsControlsVisible = true
            }
        }
        lyricsControlsResetNonce &+= 1
    }

    // MARK: - Controls

    private func controlsSection(for song: NCMSong) -> some View {
        VStack(spacing: 12) {
            playbackControlsBar(isLyricsContext: false)

            // Secondary Actions Row
            HStack(spacing: 12) {
                if let router, song.primaryArtistId != nil {
                    Button {
                        openArtistPage(for: song)
                    } label: {
                        Label("歌手", systemImage: "person.wave.2")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                }

                if let router, song.albumId > 0 {
                    Button {
                        dismiss()
                        router.push(.album(id: song.albumId, title: song.albumName.isEmpty ? "专辑详情" : song.albumName, coverURL: song.artworkLargeURL))
                    } label: {
                        Label("专辑", systemImage: "opticaldisc")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                }

                if !song.isLocal {
                    Button {
                        showAccountSheet = true
                    } label: {
                        Label("音源", systemImage: "antenna.radiowaves.left.and.right")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                }
            }
            .foregroundStyle(Color.white.opacity(0.84))
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func qualityMenu(for song: NCMSong) -> some View {
        if song.isLocal {
            Text("本地音频")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.teal)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(.teal.opacity(0.18), in: Capsule())
        } else {
            Menu {
                ForEach([SoundQualityType.standard, .exhigh, .lossless, .hires], id: \.rawValue) { quality in
                    Button {
                        ncmService.preferredQuality = quality
                    } label: {
                        HStack {
                            Text(qualityTitle(quality))
                            if ncmService.preferredQuality == quality {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(qualityTitle(ncmService.preferredQuality))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.88))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.12), in: Capsule())
            }
        }
    }

    private func qualityTitle(_ quality: SoundQualityType) -> String {
        switch quality {
        case .standard: return "标准"
        case .exhigh: return "极高"
        case .lossless: return "无损"
        case .hires: return "Hi-Res"
        default: return quality.rawValue
        }
    }

    @ViewBuilder
    private func nowPlayingDownloadButton(for song: NCMSong, manager: SongDownloadManager) -> some View {
        let state = manager.state(for: song)
        switch state {
        case .downloaded:
            Menu {
                Button(role: .destructive) {
                    manager.deleteDownload(songId: song.id, modelContext: modelContext)
                } label: {
                    Label("删除离线下载", systemImage: "trash")
                }
            } label: {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.14), in: Circle())
            }
            .accessibilityLabel("已下载")
        case .queued:
            Button {
                manager.cancelDownload(songId: song.id)
            } label: {
                ProgressView()
                    .tint(.white)
                    .controlSize(.small)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("取消下载")
        case .downloading(let progress):
            Button {
                manager.cancelDownload(songId: song.id)
            } label: {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.24), lineWidth: 2.5)
                        .frame(width: 22, height: 22)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .frame(width: 22, height: 22)
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("下载中，点击取消")
        case .idle, .failed:
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                manager.download(
                    song: song,
                    using: ncmService,
                    qualityLabel: qualityTitle(ncmService.preferredQuality),
                    modelContext: modelContext
                )
            } label: {
                Image(systemName: "arrow.down")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(state == .idle ? Color.white.opacity(0.82) : Color.orange)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("下载歌曲")
        }
    }

    // MARK: - Actions

    private func toggleFavorite(_ song: NCMSong) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let fav = favoritePlaylists.first ?? LibraryDefaults.ensureFavoritesPlaylist(in: modelContext)
        if let existing = fav.songs.first(where: { $0.songId == song.id }) {
            modelContext.delete(existing)
        } else {
            let nextIndex = (fav.songs.map(\.orderIndex).max() ?? -1) + 1
            let item = SavedPlaylistSong(song: song, orderIndex: nextIndex, playlist: fav)
            modelContext.insert(item)
        }
        fav.updatedAt = .now
        try? modelContext.save()
    }

    private func loadLyrics(for song: NCMSong) async {
        guard loadedSongId != song.id else { return }
        loadedSongId = song.id
        isLoadingLyric = true
        lyricPayload = .empty

        let localAudioURL: URL? = {
            if let direct = song.localFileURL {
                return direct
            }
            if let onlineId = song.onlineSongId {
                return downloadManager?.localFileURL(forSongId: onlineId)
            }
            return nil
        }()

        // 1. Offline cached lyrics next to the local/downloaded audio file
        if let localAudioURL,
           let cached = LocalMusicStorage.loadCachedLyrics(forAudioFileName: localAudioURL.lastPathComponent) {
            if !Task.isCancelled {
                lyricPayload = cached
                isLoadingLyric = false
            } else {
                loadedSongId = nil
            }
            return
        }

        // 2. Embedded metadata lyrics or sidecar .lrc for local audio files
        if let localAudioURL,
           let embedded = await LocalMusicStorage.extractEmbeddedLyrics(from: localAudioURL) {
            if !Task.isCancelled {
                lyricPayload = embedded
                isLoadingLyric = false
            } else {
                loadedSongId = nil
            }
            return
        }

        // 3. Online NCM lyrics (by exact onlineSongId for online/downloaded songs, or title/artist match for local tracks)
        do {
            if let raw = try await ncmService.fetchMatchedRawLyrics(for: song) {
                let payload = raw.toPayload()
                if let localAudioURL, !payload.lines.isEmpty {
                    LocalMusicStorage.saveCachedLyrics(raw, forAudioFileName: localAudioURL.lastPathComponent)
                }
                if !Task.isCancelled {
                    lyricPayload = payload
                } else {
                    loadedSongId = nil
                }
            }
        } catch {
            if Task.isCancelled {
                loadedSongId = nil
            } else {
                lyricPayload = .empty
            }
        }
        isLoadingLyric = false
    }
}

// MARK: - Playback Queue Sheet

struct PlaybackQueueSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(NCMService.self) private var ncmService
    @Environment(AudioPlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager: ThemeManager?

    private var accent: Color {
        themeManager?.accentColor(for: colorScheme) ?? Color.accentColor
    }

    var body: some View {
        NavigationStack {
            Group {
                if player.queue.isEmpty {
                    ContentUnavailableView("播放队列为空", systemImage: "music.note.list")
                } else {
                    List {
                        Section {
                            ForEach(Array(player.queue.enumerated()), id: \.offset) { index, song in
                                let isCurrent = player.currentIndex == index
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    player.playAt(index: index, using: ncmService)
                                } label: {
                                    HStack(spacing: 12) {
                                        if isCurrent {
                                            Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                                                .font(.caption.bold())
                                                .foregroundStyle(accent)
                                                .frame(width: 22)
                                                .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                                        } else {
                                            Text("\(index + 1)")
                                                .font(.caption.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                                .frame(width: 22)
                                        }

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(song.name)
                                                .font(.subheadline.weight(isCurrent ? .semibold : .regular))
                                                .foregroundStyle(isCurrent ? accent : Color.primary)
                                                .lineLimit(1)

                                            Text(song.artistsText)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }

                                        Spacer()

                                        if song.durationMs > 0 {
                                            Text(song.durationFormatted)
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            .onDelete { offsets in
                                for idx in offsets.sorted(by: >) {
                                    player.removeFromQueue(at: idx)
                                }
                            }
                            .onMove { source, destination in
                                player.moveInQueue(from: source, to: destination)
                            }
                        } header: {
                            HStack {
                                Button {
                                    player.cyclePlaybackMode()
                                } label: {
                                    Label(player.playbackMode.title, systemImage: player.playbackMode.systemImage)
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.plain)

                                Spacer()

                                Text("共 \(player.queue.count) 首")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .textCase(nil)
                        }
                        .frostedListRowBackground()
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("当前播放队列")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if player.queue.count > 1 {
                        Button("清空其余") {
                            player.clearQueueExceptCurrent()
                        }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !player.queue.isEmpty {
                        EditButton()
                    }
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.ultraThinMaterial)
    }
}

#Preview {
    MiniPlayerBar()
        .environment(NCMService())
        .environment(AudioPlayerManager())
}

private struct LyricsProgressBar: View {
    let progress: Double
    @Binding var isDragging: Bool
    let onChanged: (Double) -> Void
    let onEnded: (Double) -> Void

    private var clampedProgress: Double {
        min(max(progress, 0), 1)
    }

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let thumbWidth: CGFloat = isDragging ? 14 : 11
            let thumbHeight: CGFloat = isDragging ? 8 : 6
            let fillWidth = width * clampedProgress
            let thumbOffset = min(max(fillWidth - thumbWidth / 2, 0), max(width - thumbWidth, 0))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(height: 3)

                Capsule()
                    .fill(Color.white)
                    .frame(width: fillWidth, height: 3)

                Capsule()
                    .fill(Color.white)
                    .frame(width: thumbWidth, height: thumbHeight)
                    .offset(x: thumbOffset)
                    .animation(.easeOut(duration: 0.15), value: isDragging)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let ratio = min(max(value.location.x / width, 0), 1)
                        onChanged(ratio)
                        if !isDragging {
                            isDragging = true
                        }
                    }
                    .onEnded { value in
                        let ratio = min(max(value.location.x / width, 0), 1)
                        onChanged(ratio)
                        isDragging = false
                        onEnded(ratio)
                    }
            )
        }
        .frame(height: 24)
    }
}

private extension View {
    @ViewBuilder
    func clipWhenDragging(offset: CGFloat) -> some View {
        if offset > 0 {
            self.clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        } else {
            self
        }
    }
}

// MARK: - Directional Downward Dismiss Pan Gesture

private struct DownwardDismissPanGesture: UIGestureRecognizerRepresentable {
    let onChanged: (CGFloat) -> Void
    let onEnded: (Bool) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return velocity.y > 0 && abs(velocity.y) > abs(velocity.x) * 1.15
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {}

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let translationY = recognizer.translation(in: recognizer.view).y
        let velocityY = recognizer.velocity(in: recognizer.view).y

        switch recognizer.state {
        case .began, .changed:
            onChanged(max(0, translationY))
        case .ended:
            let shouldDismiss = translationY > 110 || (translationY > 40 && velocityY > 650)
            onEnded(shouldDismiss)
        case .cancelled, .failed:
            onEnded(false)
        default:
            break
        }
    }
}

private struct HorizontalTrackSwipePanGesture: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat, CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isEnabled: Bool = true

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard isEnabled, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.15
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        let coordinator = Coordinator()
        coordinator.isEnabled = isEnabled
        return coordinator
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let translationX = recognizer.translation(in: recognizer.view).x
        let velocityX = recognizer.velocity(in: recognizer.view).x

        switch recognizer.state {
        case .began, .changed:
            onChanged(translationX)
        case .ended:
            onEnded(translationX, velocityX)
        case .cancelled, .failed:
            onEnded(0, 0)
        default:
            break
        }
    }
}
