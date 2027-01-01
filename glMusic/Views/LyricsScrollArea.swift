import SwiftUI

// MARK: - Isolated Lyrics Scroll Area (核心歌词滚动容器，零额外 TimelineView 轮询，仅活跃逐字行复用 15Hz 进度)

struct LyricsScrollAreaView: View {
    @Environment(PlayerManager.self) private var player
    private var styleManager = LyricsStyleManager.shared
    @State private var isUserScrolling = false
    @State private var userScrollResumeTask: Task<Void, Never>?
    @State private var initialScrollTask: Task<Void, Never>?
    @State private var songScrollTask: Task<Void, Never>?
    @State private var programmaticScrollResetTask: Task<Void, Never>?
    @State private var scrollActivity = LyricsScrollActivityState()

    private static let scrollCurve = Animation.easeOut(duration: 0.28)

    var body: some View {
        GeometryReader { geo in
            let viewportHeight = geo.size.height
            let verticalInset = max(80, (viewportHeight - 50) / 2)

            ScrollViewReader { proxy in
                ZStack(alignment: .bottomTrailing) {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(
                            alignment: styleManager.alignment.horizontalAlignment,
                            spacing: styleManager.fontSize.lineSpacing / 2
                        ) {
                            if player.isLoadingLyrics {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .controlSize(.small)
                                    Text("正在加载歌词...".localized)
                                        .font(.system(size: styleManager.fontSize.inactiveFontSize))
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                                .frame(
                                    maxWidth: .infinity,
                                    minHeight: max(200, viewportHeight * 0.5),
                                    alignment: .center
                                )
                            } else if player.lyrics.isEmpty {
                                VStack(spacing: 10) {
                                    Image(systemName: "quote.bubble")
                                        .font(.system(size: 32))
                                        .foregroundStyle(.white.opacity(0.3))
                                    Text("纯音乐，请欣赏".localized)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                                .frame(
                                    maxWidth: .infinity,
                                    minHeight: max(200, viewportHeight * 0.5),
                                    alignment: .center
                                )
                            } else {
                                // 前奏间奏呼吸点提示（首行 time >= 4.0s，仅订阅 1Hz currentSecond）
                                if let first = player.lyrics.first,
                                   first.time >= 4.0,
                                   player.currentLyricIndex == 0 {
                                    LyricInterludeIndicatorView(
                                        startTime: 0,
                                        endTime: first.time,
                                        alignment: styleManager.alignment
                                    )
                                }

                                ForEach(player.lyrics.indexed()) { item in
                                    let isActive = item.index == player.currentLyricIndex
                                    let nextLine: LyricLine? = (item.index + 1 < player.lyrics.count)
                                        ? player.lyrics[item.index + 1]
                                        : nil

                                    LyricLineRowView(
                                        line: item.element,
                                        isActive: isActive,
                                        isUserScrolling: isUserScrolling,
                                        distanceTier: min(abs(item.index - player.currentLyricIndex), 4),
                                        alignment: styleManager.alignment,
                                        fontSize: styleManager.fontSize,
                                        isTranslationEnabled: styleManager.isTranslationEnabled,
                                        isRomanizationEnabled: styleManager.isRomanizationEnabled,
                                        isDepthBlurEnabled: styleManager.isDepthBlurEnabled,
                                        scrollActivity: scrollActivity,
                                        onSeek: {
                                            userScrollResumeTask?.cancel()
                                            let targetId = item.element.id
                                            markProgrammaticScroll()
                                            player.seek(to: max(0, item.element.time - player.lyricTimeOffset))
                                            withAnimation(Self.scrollCurve) {
                                                isUserScrolling = false
                                                proxy.scrollTo(targetId, anchor: .center)
                                            }
                                        }
                                    )
                                    .equatable()
                                    .id(item.element.id)

                                    // 行间长间奏呼吸点提示（间隔 >= 5.0s，仅订阅 1Hz currentSecond）
                                    if isActive, let next = nextLine {
                                        let gapStart = item.element.duration > 0
                                            ? (item.element.time + item.element.duration)
                                            : item.element.time
                                        if next.time - gapStart >= 5.0 {
                                            LyricInterludeIndicatorView(
                                                startTime: gapStart,
                                                endTime: next.time,
                                                alignment: styleManager.alignment
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: styleManager.alignment.frameAlignment)
                        .padding(.top, verticalInset)
                        .padding(.bottom, verticalInset)
                        .padding(.horizontal, 24)
                    }
                    .onScrollPhaseChange { _, newPhase in
                        switch newPhase {
                        case .interacting:
                            scrollActivity.isActivelyScrolling = true
                            userScrollResumeTask?.cancel()
                            if !isUserScrolling {
                                isUserScrolling = true
                            }
                        case .decelerating:
                            if !scrollActivity.isProgrammaticScroll {
                                scrollActivity.isActivelyScrolling = true
                                userScrollResumeTask?.cancel()
                                if !isUserScrolling {
                                    isUserScrolling = true
                                }
                            }
                        case .idle:
                            scrollActivity.isActivelyScrolling = false
                            if isUserScrolling && !scrollActivity.isProgrammaticScroll {
                                scheduleUserScrollResume(proxy: proxy)
                            }
                        default:
                            break
                        }
                    }
                    .mask {
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.08),
                                .init(color: .black, location: 0.92),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }

                    // 悬浮在右下角的“回到正在播放”胶囊按钮
                    Group {
                        if isUserScrolling {
                            Button {
                                userScrollResumeTask?.cancel()
                                markProgrammaticScroll()
                                withAnimation(Self.scrollCurve) {
                                    isUserScrolling = false
                                    scrollToCurrentActive(proxy: proxy)
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.down.to.line.compact")
                                        .font(.system(size: 11, weight: .bold))
                                    Text("回到正在播放".localized)
                                        .font(.system(size: 11, weight: .medium))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(.ultraThinMaterial, in: Capsule())
                                .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 0.8))
                                .foregroundStyle(.white)
                                .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                            }
                            .buttonStyle(.plain)
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                            .padding(.bottom, 28)
                            .padding(.trailing, 28)
                        }
                    }
                    .animation(.easeOut(duration: 0.18), value: isUserScrolling)
                }
                .onAppear {
                    initialScrollTask?.cancel()
                    initialScrollTask = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(60))
                        guard !Task.isCancelled else { return }
                        scrollToCurrentActive(proxy: proxy)
                    }
                }
                .onDisappear {
                    userScrollResumeTask?.cancel()
                    userScrollResumeTask = nil
                    initialScrollTask?.cancel()
                    initialScrollTask = nil
                    songScrollTask?.cancel()
                    songScrollTask = nil
                    programmaticScrollResetTask?.cancel()
                    programmaticScrollResetTask = nil
                }
                .onChange(of: player.currentLyricIndex) {
                    if !isUserScrolling {
                        scrollToCurrentActive(proxy: proxy)
                    }
                }
                .onChange(of: player.currentSong?.id) {
                    isUserScrolling = false
                    songScrollTask?.cancel()
                    songScrollTask = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(80))
                        guard !Task.isCancelled else { return }
                        scrollToCurrentActive(proxy: proxy)
                    }
                }
                .onChange(of: player.lyrics.count) {
                    if !isUserScrolling {
                        scrollToCurrentActive(proxy: proxy)
                    }
                }
            }
        }
    }

    private func markProgrammaticScroll() {
        scrollActivity.isProgrammaticScroll = true
        programmaticScrollResetTask?.cancel()
        programmaticScrollResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled else { return }
            scrollActivity.isProgrammaticScroll = false
            programmaticScrollResetTask = nil
        }
    }

    private func scheduleUserScrollResume(proxy: ScrollViewProxy) {
        userScrollResumeTask?.cancel()
        userScrollResumeTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4.0))
            guard !Task.isCancelled else { return }
            markProgrammaticScroll()
            withAnimation(Self.scrollCurve) {
                isUserScrolling = false
                scrollToCurrentActive(proxy: proxy)
            }
        }
    }

    private func scrollToCurrentActive(proxy: ScrollViewProxy) {
        guard player.lyrics.indices.contains(player.currentLyricIndex) else { return }
        let activeId = player.lyrics[player.currentLyricIndex].id
        markProgrammaticScroll()
        withAnimation(Self.scrollCurve) {
            proxy.scrollTo(activeId, anchor: .center)
        }
    }
}

// MARK: - Apple Music Style Interlude Breathing Dots (1Hz currentSecond 驱动，正常唱歌期间几乎 0% CPU)

private struct LyricInterludeIndicatorView: View {
    @Environment(PlayerManager.self) private var player
    let startTime: TimeInterval
    let endTime: TimeInterval
    let alignment: LyricsAlignment

    var body: some View {
        let now = max(0, Double(player.currentSecond) + player.lyricTimeOffset)
        let total = max(0.5, endTime - startTime)
        let isVisible = now >= startTime && now < (endTime - 0.5)
        let progress = min(1.0, max(0.0, (now - startTime) / total))

        if isVisible {
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { idx in
                    let segmentStart = Double(idx) / 3.0
                    let segmentProgress = min(1.0, max(0.0, (progress - segmentStart) * 3.0))
                    let opacity = 0.24 + 0.66 * segmentProgress
                    let scale = 0.88 + 0.22 * (segmentProgress > 0 && segmentProgress < 1 ? sin(segmentProgress * .pi) : 0.0)

                    Circle()
                        .fill(Color.white.opacity(opacity))
                        .frame(width: 9, height: 9)
                        .scaleEffect(scale)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: alignment.frameAlignment)
            .animation(.easeInOut(duration: 0.6), value: player.currentSecond)
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
        }
    }
}

// MARK: - Isolated Lyric Line Row View (固定字重零抖动，静态轻量景深无模糊半径动画风暴)

private struct LyricLineRowView: View, Equatable {
    let line: LyricLine
    let isActive: Bool
    let isUserScrolling: Bool
    /// 与当前行的距离档位（0=当前行，封顶 4）：远行档位不变，Equatable 可跳过重绘
    let distanceTier: Int
    let alignment: LyricsAlignment
    let fontSize: LyricsFontSize
    let isTranslationEnabled: Bool
    let isRomanizationEnabled: Bool
    let isDepthBlurEnabled: Bool
    let scrollActivity: LyricsScrollActivityState
    let onSeek: () -> Void
    @State private var isHovered = false
    @State private var justCopied = false
    @State private var copyResetTask: Task<Void, Never>?

    static func == (lhs: LyricLineRowView, rhs: LyricLineRowView) -> Bool {
        lhs.line.id == rhs.line.id &&
        lhs.line.text == rhs.line.text &&
        lhs.line.translation == rhs.line.translation &&
        lhs.line.romanization == rhs.line.romanization &&
        lhs.line.words.count == rhs.line.words.count &&
        lhs.isActive == rhs.isActive &&
        lhs.isUserScrolling == rhs.isUserScrolling &&
        lhs.distanceTier == rhs.distanceTier &&
        lhs.alignment == rhs.alignment &&
        lhs.fontSize == rhs.fontSize &&
        lhs.isTranslationEnabled == rhs.isTranslationEnabled &&
        lhs.isRomanizationEnabled == rhs.isRomanizationEnabled &&
        lhs.isDepthBlurEnabled == rhs.isDepthBlurEnabled
    }

    var body: some View {
        // 统一字重 .semibold，彻底消除激活瞬间由 1 行变 2 行引发的滚动抖动
        let baseFont = Font.system(size: fontSize.activeFontSize, weight: .semibold)
        let targetScale: CGFloat = isActive ? 1.0 : 0.90
        let scaleAnchor: UnitPoint = alignment == .center ? .center : .leading

        // distanceTier <= 1 保持清晰 0，仅远行使用轻量静态模糊；模糊半径禁止随切行动画避免 CIGaussianBlur 风暴
        let depthBlurRadius: CGFloat = {
            guard isDepthBlurEnabled, !isUserScrolling, !isActive, !isHovered else { return 0 }
            switch distanceTier {
            case 0, 1: return 0
            case 2: return 0.9
            case 3: return 1.6
            default: return 2.2
            }
        }()

        let depthOpacity: Double = {
            if isActive { return 1.0 }
            if isHovered { return 0.96 }
            if isUserScrolling {
                switch distanceTier {
                case 1: return 0.85
                case 2: return 0.78
                case 3: return 0.72
                default: return 0.68
                }
            }
            if isDepthBlurEnabled {
                switch distanceTier {
                case 1: return 0.54
                case 2: return 0.42
                case 3: return 0.34
                default: return 0.28
                }
            } else {
                switch distanceTier {
                case 1: return 0.60
                case 2: return 0.50
                case 3: return 0.40
                default: return 0.32
                }
            }
        }()

        VStack(alignment: alignment.horizontalAlignment, spacing: 4) {
            if isActive {
                // 仅活跃逐字行使用 AppKit TextKit + Metal 液态水波扫光；transition(.identity) 防止切行瞬间双层重影
                ActiveKaraokeLyricLineView(
                    line: line,
                    fontSize: fontSize.activeFontSize,
                    font: baseFont,
                    textAlignment: alignment.textAlignment,
                    inactiveColor: isHovered
                        ? Color.white.opacity(0.58)
                        : Color.white.opacity(0.36)
                )
                .transition(.identity)
            } else {
                Text(line.text)
                    .font(baseFont)
                    .lineSpacing(max(6, fontSize.activeFontSize * 0.22))
                    .multilineTextAlignment(alignment.textAlignment)
                    .foregroundStyle(.white)
                    .opacity(isHovered ? 0.92 : depthOpacity)
                    .padding(.top, 5)
                    .padding(.bottom, 4)
                    .frame(maxWidth: .infinity, alignment: alignment.frameAlignment)
                    .transition(.identity)
            }

            if isRomanizationEnabled, let roma = line.romanization, !roma.isEmpty {
                Text(roma)
                    .font(.system(
                        size: (isActive ? fontSize.activeTranslationSize : fontSize.inactiveTranslationSize) * 0.84,
                        weight: .medium
                    ))
                    .multilineTextAlignment(alignment.textAlignment)
                    .foregroundStyle(.white)
                    .opacity(isActive ? 0.68 : (isHovered ? 0.58 : depthOpacity * 0.65))
                    .frame(maxWidth: .infinity, alignment: alignment.frameAlignment)
            }

            if isTranslationEnabled, let trans = line.translation, !trans.isEmpty {
                Text(trans)
                    .font(.system(
                        size: isActive
                            ? fontSize.activeTranslationSize
                            : fontSize.inactiveTranslationSize,
                        weight: .medium
                    ))
                    .multilineTextAlignment(alignment.textAlignment)
                    .foregroundStyle(.white)
                    .opacity(isActive ? 0.85 : (isHovered ? 0.70 : depthOpacity * 0.78))
                    .frame(maxWidth: .infinity, alignment: alignment.frameAlignment)
            }
        }
        .scaleEffect(targetScale, anchor: scaleAnchor)
        .frame(maxWidth: .infinity, alignment: alignment.frameAlignment)
        .contentShape(Rectangle())
        .onTapGesture {
            onSeek()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
        .overlay(alignment: .trailing) {
            if isHovered || justCopied {
                HStack(spacing: 6) {
                    Button {
                        copyLyricLine()
                    } label: {
                        Image(systemName: justCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(justCopied ? Color.green.opacity(0.92) : Color.white.opacity(0.82))
                            .frame(width: 24, height: 20)
                            .background(Color.white.opacity(justCopied ? 0.18 : 0.12), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help((justCopied ? "已复制" : "复制歌词").localized)

                    if !isActive {
                        Text(formatTimestamp(line.time))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.78))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.12), in: Capsule())
                            .contentShape(Capsule())
                            .onTapGesture {
                                onSeek()
                            }
                    }
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.42), in: Capsule())
                .padding(.trailing, 10)
                .transition(.opacity)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHovered && !isActive ? Color.white.opacity(0.06) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { isHovering in
            // 滚动期间跳过 hover 进入，避免掠过指针时触发大量重绘与状态震荡
            if isHovering && scrollActivity.isActivelyScrolling {
                return
            }
            if isHovered != isHovering {
                isHovered = isHovering
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
        .animation(.easeOut(duration: 0.24), value: isActive)
        .animation(.easeOut(duration: 0.24), value: distanceTier)
        .animation(.easeInOut(duration: 0.18), value: isHovered)
        .animation(.easeInOut(duration: 0.16), value: justCopied)
        .modifier(ConditionalDepthBlur(radius: depthBlurRadius))
        .animation(nil, value: depthBlurRadius)
    }

    private func copyLyricLine() {
        var text = line.text
        if isTranslationEnabled, let trans = line.translation, !trans.isEmpty {
            text += "\n" + trans
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        copyResetTask?.cancel()
        justCopied = true
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            justCopied = false
            copyResetTask = nil
        }
    }

    private func formatTimestamp(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

// MARK: - 仅活跃逐字行使用 AppKit TextKit + CoreAnimation 硬件遮罩（主窗口 SwiftUI 0Hz 零脏标记传播）

private struct ConditionalDepthBlur: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        if radius > 0.01 {
            content.blur(radius: radius)
        } else {
            content
        }
    }
}

private struct ActiveKaraokeLyricLineView: View {
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var theme
    private var styleManager = LyricsStyleManager.shared
    let line: LyricLine
    let fontSize: CGFloat
    let font: Font
    let textAlignment: TextAlignment
    let inactiveColor: Color

    private var resolvedAccentColor: Color {
        if styleManager.followArtworkAccent, let artwork = player.currentArtwork {
            let palette = ArtworkColorExtractor.shared.extractPalette(
                from: artwork,
                forSongId: player.currentSong?.id ?? 0
            )
            return Color(nsColor: palette.primary)
        }
        return theme.accentColor
    }

    var body: some View {
        let accent = resolvedAccentColor
        if !line.isWordSynced {
            KaraokeLyricLineView(
                text: line.text,
                isActive: true,
                progress: 1.0,
                font: font,
                textAlignment: textAlignment,
                inactiveColor: inactiveColor,
                accentColor: accent,
                words: [],
                currentTime: 0
            )
        } else {
            KaraokeLineRepresentable(
                line: line,
                fontSize: fontSize,
                textAlignment: textAlignment,
                inactiveColor: inactiveColor,
                accentColor: accent,
                player: player
            )
            .frame(maxWidth: .infinity, alignment: textAlignment == .center ? .center : (textAlignment == .trailing ? .trailing : .leading))
        }
    }
}

/// 非 `@Observable` 滚动活动标志箱，避免滚动相位变化触发 SwiftUI 全树脏标记
@MainActor
private final class LyricsScrollActivityState {
    var isActivelyScrolling = false
    var isProgrammaticScroll = false
}

#if DEBUG
#Preview("歌词布局测试") {
    let player = LyricsPreviewData.makePlayer()

    LyricsView()
        .environment(player)
        .environment(ThemeManager.shared)
        .environment(LanguageManager.shared)
        .frame(width: 1200, height: 760)
}
#endif
