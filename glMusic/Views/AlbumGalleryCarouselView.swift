//
//  AlbumGalleryCarouselView.swift
//  glMusic
//

import SwiftUI
import AppKit

// MARK: - Pure 3D Perspective Fan Layout Math

nonisolated enum AlbumGalleryLayoutMath {
    static let cardWidth: CGFloat = 204
    static let cardHeight: CGFloat = 272 // Exact 3:4 portrait aspect ratio
    static let firstNeighborStep: CGFloat = 152
    static let tailNeighborStep: CGFloat = 58
    static let maxRotationDegrees: Double = 44.0
    static let perspective: CGFloat = 0.65
    static let maxVisibleNeighbors: Int = 6
    static let scrollSlotWidth: CGFloat = 140

    static func initialCenterIndex(count: Int) -> Int {
        count <= 0 ? 0 : count / 2
    }

    static func clampedIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(index, 0), count - 1)
    }

    static func sideMargin(viewportWidth: CGFloat) -> CGFloat {
        max(0, (max(viewportWidth, 1) - scrollSlotWidth) / 2)
    }

    static func normalizedScrollOffsetX(contentOffsetX: CGFloat, leadingInset: CGFloat) -> CGFloat {
        contentOffsetX + leadingInset
    }

    static func projectedHitWidth(for relativeOffset: CGFloat) -> CGFloat {
        let radians = rotationDegrees(for: relativeOffset) * .pi / 180.0
        return max(44, cardWidth * abs(cos(radians)) * scale(for: relativeOffset))
    }

    static func totalContentWidth(containerWidth: CGFloat, itemCount: Int) -> CGFloat {
        max(containerWidth, 1) + CGFloat(max(0, itemCount - 1)) * scrollSlotWidth
    }

    static func scrollOffsetX(for index: Int, itemCount: Int) -> CGFloat {
        CGFloat(clampedIndex(index, count: itemCount)) * scrollSlotWidth
    }

    static func snappedScrollOffsetX(proposedX: CGFloat, itemCount: Int) -> CGFloat {
        guard itemCount > 1 else { return 0 }
        let maxOffset = CGFloat(itemCount - 1) * scrollSlotWidth
        let clamped = min(max(proposedX, 0), maxOffset)
        return (clamped / scrollSlotWidth).rounded() * scrollSlotWidth
    }

    static func nearestIndex(for scrollOffsetX: CGFloat, itemCount: Int) -> Int {
        clampedIndex(Int((scrollOffsetX / scrollSlotWidth).rounded()), count: itemCount)
    }

    static func isVisible(relativeOffset: CGFloat, maxNeighbors: Int = maxVisibleNeighbors) -> Bool {
        abs(relativeOffset) <= CGFloat(maxNeighbors) + 1.5
    }

    static func horizontalOffset(for relativeOffset: CGFloat) -> CGFloat {
        let sign: CGFloat = relativeOffset >= 0 ? 1 : -1
        let d = abs(relativeOffset)
        let elbowFactor = tanh(d * 1.45) / tanh(1.45)
        let magnitude = tailNeighborStep * d + (firstNeighborStep - tailNeighborStep) * elbowFactor
        return sign * magnitude
    }

    /// Positive Y-axis rotation brings the LEFT edge closer (taller) and pushes the RIGHT edge away (shorter).
    /// Left cards (`relativeOffset < 0`) need positive angles; right cards (`relativeOffset > 0`) need negative angles.
    static func rotationDegrees(for relativeOffset: CGFloat) -> Double {
        -maxRotationDegrees * tanh(Double(relativeOffset) * 1.65)
    }

    static func scale(for relativeOffset: CGFloat) -> CGFloat {
        let d = abs(relativeOffset)
        return max(0.86, 1.0 - 0.06 * min(d, 1.0) - 0.012 * max(0, d - 1.0))
    }

    static func zIndex(for relativeOffset: CGFloat) -> Double {
        100.0 - Double(abs(relativeOffset))
    }

    static func dimmingOpacity(for relativeOffset: CGFloat) -> Double {
        min(0.32, Double(abs(relativeOffset)) * 0.05)
    }
}

// MARK: - Projected 3D Card Hit-Test Shape

private nonisolated struct ProjectedCardHitShape: Shape {
    let hitWidth: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let clampedWidth = min(rect.width, max(1, hitWidth))
        let hitRect = CGRect(
            x: rect.midX - clampedWidth / 2,
            y: rect.minY,
            width: clampedWidth,
            height: rect.height
        )
        return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: hitRect)
    }
}

// MARK: - 3D Featured Album Gallery Carousel

struct AlbumGalleryCarouselView: View {
    let albums: [APIAlbumDetail]
    var isFocused: Bool = false
    @Binding var selectedIndex: Int
    var onSelect: (APIAlbumDetail) -> Void
    var onPlay: (APIAlbumDetail) async -> Void

    @Environment(ThemeManager.self) private var themeManager
    @State private var scrollPosition = ScrollPosition(idType: Int.self)
    @State private var normalizedOffsetX: CGFloat = 0
    @State private var viewportWidth: CGFloat = 900
    @State private var isHoveringCarousel = false
    @State private var lastScrollSyncedIndex: Int?

    private var clampedSelectedIndex: Int {
        AlbumGalleryLayoutMath.clampedIndex(selectedIndex, count: albums.count)
    }

    private var sideMargin: CGFloat {
        AlbumGalleryLayoutMath.sideMargin(viewportWidth: viewportWidth)
    }

    private var effectiveCenter: CGFloat {
        normalizedOffsetX / AlbumGalleryLayoutMath.scrollSlotWidth
    }

    private var canStepLeft: Bool { clampedSelectedIndex > 0 }
    private var canStepRight: Bool { clampedSelectedIndex < albums.count - 1 }

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(0..<albums.count, id: \.self) { idx in
                        Color.clear
                            .frame(width: AlbumGalleryLayoutMath.scrollSlotWidth, height: 304)
                            .id(idx)
                    }
                }
                .scrollTargetLayout()
                .overlay(alignment: .leading) {
                    cardsStage
                        .frame(width: viewportWidth, height: 304)
                        .offset(x: normalizedOffsetX - sideMargin)
                }
            }
            .contentMargins(.horizontal, sideMargin, for: .scrollContent)
            .scrollPosition($scrollPosition, anchor: .center)
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                AlbumGalleryLayoutMath.normalizedScrollOffsetX(
                    contentOffsetX: geo.contentOffset.x,
                    leadingInset: geo.contentInsets.leading
                )
            } action: { _, newNormalizedX in
                normalizedOffsetX = newNormalizedX
                let nearest = AlbumGalleryLayoutMath.nearestIndex(for: newNormalizedX, itemCount: albums.count)
                if nearest != selectedIndex {
                    lastScrollSyncedIndex = nearest
                    selectedIndex = nearest
                }
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                if newWidth > 0 {
                    viewportWidth = newWidth
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 304)
            .overlay(alignment: .leading) {
                if canStepLeft {
                    arrowButton(systemName: "chevron.compact.left") {
                        stepTo(clampedSelectedIndex - 1)
                    }
                    .padding(.leading, 12)
                    .opacity(isHoveringCarousel ? 1 : 0)
                    .allowsHitTesting(isHoveringCarousel)
                }
            }
            .overlay(alignment: .trailing) {
                if canStepRight {
                    arrowButton(systemName: "chevron.compact.right") {
                        stepTo(clampedSelectedIndex + 1)
                    }
                    .padding(.trailing, 12)
                    .opacity(isHoveringCarousel ? 1 : 0)
                    .allowsHitTesting(isHoveringCarousel)
                }
            }
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.15)) {
                    isHoveringCarousel = hovering
                }
            }

            if albums.count > 1 {
                paginationDots
            }
        }
        .onAppear {
            syncScroll(to: clampedSelectedIndex, animated: false)
        }
        .onChange(of: selectedIndex) { _, newValue in
            if lastScrollSyncedIndex == newValue {
                lastScrollSyncedIndex = nil
                return
            }
            syncScroll(to: newValue, animated: true)
        }
        .onChange(of: albums.count) { _, newCount in
            let safe = AlbumGalleryLayoutMath.clampedIndex(selectedIndex, count: newCount)
            if selectedIndex != safe {
                lastScrollSyncedIndex = safe
                selectedIndex = safe
            }
            syncScroll(to: safe, animated: false)
        }
    }

    private var cardsStage: some View {
        let visibleItems = albums.indexed()
            .map { (index: $0.index, album: $0.element, offset: CGFloat($0.index) - effectiveCenter) }
            .filter { AlbumGalleryLayoutMath.isVisible(relativeOffset: $0.offset) }
            .sorted { lhs, rhs in
                let absL = abs(lhs.offset)
                let absR = abs(rhs.offset)
                if absL != absR { return absL > absR }
                return lhs.index < rhs.index
            }

        return ZStack {
            ForEach(visibleItems, id: \.album.id) { item in
                let scale = AlbumGalleryLayoutMath.scale(for: item.offset)
                let angle = AlbumGalleryLayoutMath.rotationDegrees(for: item.offset)
                let xOffset = AlbumGalleryLayoutMath.horizontalOffset(for: item.offset)
                let zIndex = AlbumGalleryLayoutMath.zIndex(for: item.offset)
                let dimming = AlbumGalleryLayoutMath.dimmingOpacity(for: item.offset)
                let hitWidth = AlbumGalleryLayoutMath.projectedHitWidth(for: item.offset)
                let isCenter = item.index == clampedSelectedIndex
                let isNearCenter = abs(item.offset) <= 2.0

                AlbumGalleryCard(
                    album: item.album,
                    isCenter: isCenter,
                    isNearCenter: isNearCenter,
                    isFocused: isFocused && isCenter,
                    dimmingOpacity: dimming,
                    onPlay: {
                        await onPlay(item.album)
                    }
                )
                .scaleEffect(scale)
                .rotation3DEffect(
                    .degrees(angle),
                    axis: (x: 0, y: 1, z: 0),
                    perspective: AlbumGalleryLayoutMath.perspective
                )
                .contentShape(ProjectedCardHitShape(hitWidth: hitWidth, cornerRadius: 12))
                .onTapGesture {
                    if isCenter {
                        onSelect(item.album)
                    } else {
                        stepTo(item.index)
                    }
                }
                .offset(x: xOffset)
                .zIndex(zIndex)
            }
        }
    }

    private var paginationDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<albums.count, id: \.self) { idx in
                let isActive = idx == clampedSelectedIndex
                Button {
                    stepTo(idx)
                } label: {
                    Capsule()
                        .fill(isActive ? themeManager.accentColor : Color.primary.opacity(0.22))
                        .frame(width: isActive ? 18 : 6, height: 6)
                        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: isActive)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .contentShape(Rectangle().inset(by: -4))
            }
        }
        .padding(.bottom, 2)
    }

    private func stepTo(_ index: Int) {
        let clamped = AlbumGalleryLayoutMath.clampedIndex(index, count: albums.count)
        lastScrollSyncedIndex = clamped
        selectedIndex = clamped
        syncScroll(to: clamped, animated: true)
    }

    private func syncScroll(to index: Int, animated: Bool) {
        let clamped = AlbumGalleryLayoutMath.clampedIndex(index, count: albums.count)
        let targetX = AlbumGalleryLayoutMath.scrollOffsetX(for: clamped, itemCount: albums.count)
        if animated {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                scrollPosition.scrollTo(id: clamped, anchor: .center)
            }
        } else {
            normalizedOffsetX = targetX
            scrollPosition.scrollTo(id: clamped, anchor: .center)
        }
    }

    private func arrowButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 54)
                .background(Color.black.opacity(0.5), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 0.6))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusable(false)
    }
}

// MARK: - 3:4 Portrait Album Gallery Card

private struct AlbumGalleryCard: View {
    let album: APIAlbumDetail
    let isCenter: Bool
    let isNearCenter: Bool
    let isFocused: Bool
    let dimmingOpacity: Double
    var onPlay: () async -> Void

    @Environment(ThemeManager.self) private var themeManager
    @State private var coverImage: NSImage?
    @State private var loadTask: Task<Void, Never>?
    @State private var isHovering = false
    @State private var isPlayingLoading = false

    private static let cornerRadius: CGFloat = 12
    private static let imageTargetSize: CGFloat = 240

    private var coverURL: String? {
        album.coverUrl ?? album.picUrl?.httpsURL
    }

    private var cacheKey: String {
        ImagePipelineManager.cacheKey(for: coverURL ?? "", targetSize: Self.imageTargetSize, scale: 2.0)
    }

    private var displayedImage: NSImage? {
        coverImage ?? SongThumbnailCache.shared.image(forKey: cacheKey)
    }

    private var subtitleText: String {
        let artist = album.artist?.name ?? ""
        let year = album.publishYear
        if !artist.isEmpty && !year.isEmpty {
            return "\(artist) · \(year)"
        }
        return artist.isEmpty ? year : artist
    }

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)

        ZStack(alignment: .bottom) {
            // 1. Ambient blurred backdrop
            ambientBackdrop

            // 2. Crisp top 1:1 album artwork blending into the footer
            VStack(spacing: 0) {
                topArtwork
                Spacer(minLength: 0)
            }

            // 3. Bottom frosted glass info footer
            bottomFooter
        }
        .frame(width: AlbumGalleryLayoutMath.cardWidth, height: AlbumGalleryLayoutMath.cardHeight)
        .clipShape(cardShape)
        .overlay(
            // 4. Depth dimming veil for receding cards
            cardShape
                .fill(Color.black.opacity(dimmingOpacity))
                .allowsHitTesting(false)
        )
        .overlay(
            // 5. Glass rim highlight / focus ring
            cardShape
                .stroke(
                    isFocused
                        ? themeManager.accentColor
                        : Color.white.opacity(isCenter ? 0.30 : 0.14),
                    lineWidth: isFocused ? 2.0 : 0.8
                )
                .allowsHitTesting(false)
        )
        .shadow(
            color: .black.opacity(isCenter ? 0.32 : 0.18),
            radius: isCenter ? 18 : 8,
            y: isCenter ? 10 : 4
        )
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.16)) {
                isHovering = hovering
            }
        }
        .onAppear { startLoadingCover() }
        .onDisappear {
            loadTask?.cancel()
            loadTask = nil
        }
        .onChange(of: coverURL) { _, _ in
            coverImage = nil
            startLoadingCover()
        }
    }

    @ViewBuilder
    private var ambientBackdrop: some View {
        ZStack {
            if isNearCenter, let img = displayedImage {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: AlbumGalleryLayoutMath.cardWidth, height: AlbumGalleryLayoutMath.cardHeight)
                    .scaleEffect(1.2)
                    .blur(radius: 24)
            } else {
                LinearGradient(
                    colors: [
                        Color(white: 0.24),
                        Color(white: 0.12)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            LinearGradient(
                colors: [
                    Color.black.opacity(0.28),
                    Color.black.opacity(0.58)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: AlbumGalleryLayoutMath.cardWidth, height: AlbumGalleryLayoutMath.cardHeight)
        .clipped()
    }

    private var topArtwork: some View {
        Group {
            if let img = displayedImage {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        Image(systemName: "opticaldisc")
                            .font(.system(size: 36, weight: .light))
                            .foregroundStyle(.white.opacity(0.45))
                    )
            }
        }
        .frame(width: AlbumGalleryLayoutMath.cardWidth, height: AlbumGalleryLayoutMath.cardWidth)
        .clipped()
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0.0),
                    .init(color: .black, location: 0.88),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var bottomFooter: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(album.name)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if !subtitleText.isEmpty {
                    Text(subtitleText)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            if isCenter {
                Button {
                    guard !isPlayingLoading else { return }
                    isPlayingLoading = true
                    Task { @MainActor in
                        await onPlay()
                        isPlayingLoading = false
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(themeManager.accentColor)
                            .frame(width: 32, height: 32)
                            .shadow(color: .black.opacity(0.32), radius: 6, y: 2)

                        if isPlayingLoading {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .offset(x: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .focusable(false)
                .scaleEffect((isHovering || isFocused || isPlayingLoading) ? 1.06 : 0.96)
                .opacity((isHovering || isFocused || isPlayingLoading) ? 1.0 : 0.88)
                .animation(.easeInOut(duration: 0.16), value: isHovering)
                .animation(.easeInOut(duration: 0.16), value: isFocused)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .center)
        .background {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.22),
                        Color.black.opacity(0.52)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }

    private func startLoadingCover() {
        let key = cacheKey
        if SongThumbnailCache.shared.image(forKey: key) != nil {
            return
        }
        guard let remote = coverURL, !remote.isEmpty else { return }

        loadTask?.cancel()
        loadTask = Task { @MainActor in
            do { try await Task.sleep(nanoseconds: 60_000_000) } catch { return }
            guard !Task.isCancelled else { return }
            if let img = await ImagePipelineManager.shared.loadImage(
                for: remote,
                targetSize: Self.imageTargetSize,
                scale: 2.0
            ), !Task.isCancelled {
                self.coverImage = img
            }
        }
    }
}
