//
//  DesktopLyricsDisplayArea.swift
//  glMusic
//

import AppKit
import QuartzCore
import SwiftUI

// MARK: - 独立歌词渲染展示区 (彻底隔离播放进度刷新，保护毛玻璃与窗口背景 0 重绘)

struct DesktopLyricsDisplayArea: View {
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    var manager: DesktopLyricsManager

    private var currentLyric: LyricLine? {
        player.lyrics.indices.contains(player.currentLyricIndex) ? player.lyrics[player.currentLyricIndex] : nil
    }

    private var nextLyric: LyricLine? {
        let nextIndex = player.currentLyricIndex + 1
        return player.lyrics.indices.contains(nextIndex) ? player.lyrics[nextIndex] : nil
    }

    private var subFontSize: CGFloat { max(12, manager.fontSize * 0.65) }

    var body: some View {
        if manager.isShowing {
            VStack(spacing: 3) {
                if let current = currentLyric {
                    DesktopKaraokeLine(
                        line: current,
                        fontSize: manager.fontSize
                    )
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .center)

                    if manager.showTranslation, let trans = current.translation, !trans.isEmpty {
                        secondaryLine(trans, opacity: 0.85)
                    } else if let next = nextLyric {
                        secondaryLine(next.text, opacity: 0.65)
                    }
                } else if let song = player.currentSong {
                    Text(song.name + " - " + song.displayArtist)
                        .font(.system(size: manager.fontSize, weight: .bold))
                        .foregroundStyle(Color.white)
                        .shadow(color: .black.opacity(0.8), radius: 3, x: 0, y: 1)
                        .lineLimit(1)
                    secondaryLine("正在准备歌词...".localized, opacity: 0.6, withShadow: false)
                } else {
                    Text("glMusic")
                        .font(.system(size: manager.fontSize, weight: .bold))
                        .foregroundStyle(themeManager.accentColor)
                        .shadow(color: .black.opacity(0.8), radius: 3, x: 0, y: 1)
                    secondaryLine("优雅的原生音乐播放器".localized, opacity: 0.6, withShadow: false)
                }
            }
        }
    }

    @ViewBuilder
    private func secondaryLine(
        _ text: String,
        opacity: Double,
        withShadow: Bool = true
    ) -> some View {
        Text(text)
            .font(.system(size: subFontSize, weight: .medium))
            .foregroundStyle(Color.white.opacity(opacity))
            .lineLimit(1)
            .shadow(color: withShadow ? .black.opacity(0.85) : .clear, radius: 2, x: 0, y: 1)
    }
}

// MARK: - 单行桌面卡拉OK文字（逐字行直连 15Hz 硬件通道，完全脱离 @Observable currentTime）

private struct DesktopKaraokeLine: View {
    @Environment(PlayerManager.self) private var player
    let line: LyricLine
    let fontSize: CGFloat

    var body: some View {
        if !line.isWordSynced {
            // 行级歌词：不订阅 player.currentTime，整行静态高亮（0Hz）
            KaraokeLyricLineView(
                text: line.text,
                isActive: true,
                progress: 1.0,
                font: .system(size: fontSize, weight: .heavy),
                textAlignment: .center,
                inactiveColor: Color.white.opacity(0.45),
                customGradient: [.white, .white],
                wraps: false
            )
            .shadow(color: .black.opacity(0.95), radius: 3, x: 0, y: 1)
        } else {
            DesktopKaraokeLineRepresentable(
                line: line,
                fontSize: fontSize,
                player: player
            )
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

private struct DesktopKaraokeLineRepresentable: NSViewRepresentable {
    let line: LyricLine
    let fontSize: CGFloat
    let player: PlayerManager

    func makeNSView(context: Context) -> DesktopKaraokeNSView {
        let view = DesktopKaraokeNSView()
        view.configure(line: line, fontSize: fontSize, player: player)
        return view
    }

    func updateNSView(_ nsView: DesktopKaraokeNSView, context: Context) {
        nsView.configure(line: line, fontSize: fontSize, player: player)
    }

    static func dismantleNSView(_ nsView: DesktopKaraokeNSView, coordinator: ()) {
        nsView.detachFromPlayer()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DesktopKaraokeNSView, context: Context) -> CGSize? {
        let width = proposal.width.flatMap { $0.isFinite && $0 > 1 ? $0 : nil } ?? 640
        let height = ceil(fontSize * 1.35) + 8
        return CGSize(width: width, height: height)
    }
}

@MainActor
private final class DesktopKaraokeNSView: NSView {
    private struct WordSegment {
        let minX: CGFloat
        let maxX: CGFloat
        let startTime: TimeInterval
        let duration: TimeInterval
    }

    private static let sharedColorSpace = CGColorSpaceCreateDeviceRGB()
    private static let featherWidth: CGFloat = 14.0
    private static let topPadding: CGFloat = 4.0
    private static let horizontalInset: CGFloat = 6.0

    private static let sharedFeatherTipImage: CGImage? = {
        let w = 24
        let h = 2
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: sharedColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let colors = [
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0)
        ] as CFArray
        guard let grad = CGGradient(colorsSpace: sharedColorSpace, colors: colors, locations: [0.0, 1.0]) else { return nil }
        ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: CGFloat(w), y: 0), options: [])
        return ctx.makeImage()
    }()

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private let inactiveLayer = CALayer()
    private let activeLayer = CALayer()
    private let maskContainerLayer = CALayer()
    private let solidLayer = CALayer()
    private let tipLayer = CALayer()

    private var segments: [WordSegment] = []
    private var textMinX: CGFloat = 0
    private var textMaxX: CGFloat = 0
    private var rowHeight: CGFloat = 0
    private var lineStartTime: TimeInterval = 0
    private var lineEndTime: TimeInterval = 0
    private var lastSweepWidth: CGFloat = -1

    private var currentLineId: UUID?
    private var currentLine: LyricLine?
    private var currentFontSize: CGFloat = 22
    private var lastRenderedWidth: CGFloat = 0
    private var lastRenderedScale: CGFloat = 0
    private var needsTextureRebuild = true

    private weak var player: PlayerManager?
    private var tickToken: UUID?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        let root = CALayer()
        root.backgroundColor = CGColor.clear
        root.contentsGravity = .topLeft
        root.masksToBounds = false
        self.layer = root

        inactiveLayer.contentsGravity = .topLeft
        activeLayer.contentsGravity = .topLeft
        maskContainerLayer.masksToBounds = false
        activeLayer.mask = maskContainerLayer

        solidLayer.backgroundColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        solidLayer.isHidden = true
        tipLayer.contents = Self.sharedFeatherTipImage
        tipLayer.isHidden = true

        maskContainerLayer.addSublayer(solidLayer)
        maskContainerLayer.addSublayer(tipLayer)

        root.addSublayer(inactiveLayer)
        root.addSublayer(activeLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            attachToPlayerIfNeeded()
            if bounds.width > 1 {
                rebuildIfNeeded(width: bounds.width)
            }
            if let player {
                updateProgress(at: player.liveLyricTime())
            }
        } else {
            detachFromPlayer()
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if newSize.width > 1 {
            rebuildIfNeeded(width: newSize.width)
        }
    }

    override func layout() {
        super.layout()
        if bounds.width > 1 {
            rebuildIfNeeded(width: bounds.width)
        }
    }

    func configure(line: LyricLine, fontSize: CGFloat, player: PlayerManager) {
        let contentChanged = currentLineId != line.id
            || currentLine?.words.count != line.words.count
            || currentLine?.text != line.text
            || abs(currentFontSize - fontSize) > 0.1

        self.currentLineId = line.id
        self.currentLine = line
        self.currentFontSize = fontSize
        self.player = player

        attachToPlayerIfNeeded()

        if contentChanged {
            needsTextureRebuild = true
            lastSweepWidth = -1
        }
        if bounds.width > 1 {
            rebuildIfNeeded(width: bounds.width)
        }
        updateProgress(at: player.liveLyricTime())
    }

    private func attachToPlayerIfNeeded() {
        guard tickToken == nil, let player else { return }
        tickToken = player.addKaraokeTickHandler { [weak self] effectiveTime in
            self?.updateProgress(at: effectiveTime)
        }
    }

    func detachFromPlayer() {
        if let token = tickToken {
            player?.removeKaraokeTickHandler(token)
            tickToken = nil
        }
    }

    private func rebuildIfNeeded(width: CGFloat) {
        guard let line = currentLine else { return }
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        guard needsTextureRebuild || abs(width - lastRenderedWidth) > 0.5 || abs(scale - lastRenderedScale) > 0.05 else {
            return
        }

        needsTextureRebuild = false
        lastRenderedWidth = width
        lastRenderedScale = scale

        let renderHeight = ceil(currentFontSize * 1.35) + 8
        let renderSize = CGSize(width: ceil(width), height: renderHeight)
        let innerWidth = max(1, width - Self.horizontalInset * 2)
        let text = line.words.isEmpty ? line.text : line.words.map(\.text).joined()

        let inactiveImage = renderShadowedSingleLine(
            text: text,
            color: NSColor.white.withAlphaComponent(0.45),
            innerWidth: innerWidth,
            renderSize: renderSize,
            scale: scale
        )
        let activeImage = renderShadowedSingleLine(
            text: text,
            color: .white,
            innerWidth: innerWidth,
            renderSize: renderSize,
            scale: scale
        )

        extractSegments(line: line, text: text, innerWidth: innerWidth)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let frameRect = CGRect(origin: .zero, size: renderSize)
        inactiveLayer.frame = frameRect
        inactiveLayer.contentsScale = scale
        inactiveLayer.contents = inactiveImage

        activeLayer.frame = frameRect
        activeLayer.contentsScale = scale
        activeLayer.contents = activeImage

        maskContainerLayer.frame = frameRect
        solidLayer.contentsScale = scale
        tipLayer.contentsScale = scale
        solidLayer.frame = CGRect(x: textMinX, y: 0, width: 0, height: rowHeight)
        tipLayer.frame = CGRect(x: textMinX, y: 0, width: 0, height: rowHeight)
        solidLayer.isHidden = true
        tipLayer.isHidden = true
        lastSweepWidth = -1

        CATransaction.commit()

        if let player {
            updateProgress(at: player.liveLyricTime())
        }
    }

    private func makeSingleLineTextKit(
        text: String,
        color: NSColor,
        innerWidth: CGFloat
    ) -> (NSTextStorage, NSLayoutManager, NSTextContainer) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: currentFontSize, weight: .heavy),
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        let storage = NSTextStorage(string: text, attributes: attrs)
        let layoutManager = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: innerWidth, height: ceil(currentFontSize * 1.45)))
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = 1
        container.lineBreakMode = .byTruncatingTail
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)
        return (storage, layoutManager, container)
    }

    private func renderShadowedSingleLine(
        text: String,
        color: NSColor,
        innerWidth: CGFloat,
        renderSize: CGSize,
        scale: CGFloat
    ) -> CGImage? {
        let pxW = max(1, Int((renderSize.width * scale).rounded(.up)))
        let pxH = max(1, Int((renderSize.height * scale).rounded(.up)))
        guard let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: pxW * 4,
            space: Self.sharedColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.translateBy(x: 0, y: CGFloat(pxH))
        ctx.scaleBy(x: scale, y: -scale)

        let shadowColor = NSColor.black.withAlphaComponent(0.95).cgColor
        ctx.setShadow(offset: CGSize(width: 0, height: -scale), blur: 3.0 * scale, color: shadowColor)

        let (storage, layoutManager, container) = makeSingleLineTextKit(text: text, color: color, innerWidth: innerWidth)
        _ = storage
        layoutManager.ensureLayout(for: container)
        let glyphRange = layoutManager.glyphRange(for: container)

        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: CGPoint(x: Self.horizontalInset, y: Self.topPadding))
        NSGraphicsContext.restoreGraphicsState()

        return ctx.makeImage()
    }

    private func extractSegments(line: LyricLine, text: String, innerWidth: CGFloat) {
        let (storage, layoutManager, container) = makeSingleLineTextKit(text: text, color: .white, innerWidth: innerWidth)
        layoutManager.ensureLayout(for: container)

        let used = layoutManager.usedRect(for: container)
        var minX = CGFloat.greatestFiniteMagnitude
        var maxX = CGFloat.zero
        var built: [WordSegment] = []
        var utf16Cursor = 0

        for word in line.words {
            let wordLen = (word.text as NSString).length
            defer { utf16Cursor += wordLen }
            guard wordLen > 0, utf16Cursor < storage.length else { continue }
            let clampedLen = min(wordLen, storage.length - utf16Cursor)
            let charRange = NSRange(location: utf16Cursor, length: clampedLen)
            let glyphRange = layoutManager.glyphRange(forCharacterRange: charRange, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { continue }

            layoutManager.enumerateEnclosingRects(
                forGlyphRange: glyphRange,
                withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                in: container
            ) { rect, _ in
                guard rect.width > 0.1 else { return }
                let x0 = rect.minX + Self.horizontalInset
                let x1 = rect.maxX + Self.horizontalInset
                minX = min(minX, x0)
                maxX = max(maxX, x1)
                built.append(WordSegment(
                    minX: x0,
                    maxX: x1,
                    startTime: word.time,
                    duration: max(0.01, word.duration)
                ))
            }
        }

        built.sort { $0.startTime < $1.startTime }
        self.segments = built
        self.rowHeight = ceil(currentFontSize * 1.35) + 8
        self.lineStartTime = line.words.first?.time ?? line.time
        self.lineEndTime = line.words.last.map { $0.time + $0.duration } ?? (line.time + line.duration)

        if minX < maxX {
            self.textMinX = floor(minX) - 4
            self.textMaxX = ceil(maxX) + 4
        } else {
            self.textMinX = max(0, floor(used.minX + Self.horizontalInset) - 4)
            self.textMaxX = ceil(used.maxX + Self.horizontalInset) + 4
        }
    }

    private func updateProgress(at effectiveTime: TimeInterval) {
        let fullWidth = max(0, textMaxX - textMinX)
        guard fullWidth > 0.5 else { return }

        let targetX = computeSweepEdgeX(at: effectiveTime)
        let targetWidth = min(fullWidth, max(0, targetX - textMinX))
        if abs(targetWidth - lastSweepWidth) < 0.5 {
            return
        }

        let wasSolidHidden = solidLayer.isHidden
        let wasTipHidden = tipLayer.isHidden
        let willShowTip = !(targetWidth <= 0.1 || targetWidth >= fullWidth - 0.5)
        let willShowSolid = targetWidth >= fullWidth - 0.5
            ? true
            : (willShowTip && max(0, targetWidth - min(Self.featherWidth, targetWidth)) > 0.1)
        let visibilityFlipped = (willShowSolid == wasSolidHidden) || (willShowTip == wasTipHidden)

        let prevWidth = lastSweepWidth
        let isSmoothForward = prevWidth >= 0
            && targetWidth >= prevWidth
            && (targetWidth - prevWidth) < 80
            && !visibilityFlipped
        lastSweepWidth = targetWidth

        CATransaction.begin()
        if isSmoothForward {
            CATransaction.setDisableActions(false)
            CATransaction.setAnimationDuration(1.0 / 15.0)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
        } else {
            CATransaction.setDisableActions(true)
        }

        if targetWidth <= 0.1 {
            solidLayer.isHidden = true
            tipLayer.isHidden = true
        } else if targetWidth >= fullWidth - 0.5 {
            solidLayer.isHidden = false
            solidLayer.frame = CGRect(x: textMinX, y: 0, width: fullWidth, height: rowHeight)
            tipLayer.isHidden = true
        } else {
            let tipW = min(Self.featherWidth, targetWidth)
            let solidW = max(0, targetWidth - tipW)
            solidLayer.isHidden = solidW <= 0.1
            solidLayer.frame = CGRect(x: textMinX, y: 0, width: solidW, height: rowHeight)
            tipLayer.isHidden = false
            tipLayer.frame = CGRect(x: textMinX + solidW, y: 0, width: tipW, height: rowHeight)
        }

        CATransaction.commit()
    }

    private func computeSweepEdgeX(at time: TimeInterval) -> CGFloat {
        if !segments.isEmpty, let first = segments.first, let last = segments.last {
            if time <= first.startTime { return textMinX }
            if time >= last.startTime + last.duration { return textMaxX }

            var edgeX = textMinX
            for seg in segments {
                if time >= seg.startTime + seg.duration {
                    edgeX = max(edgeX, seg.maxX)
                } else if time > seg.startTime {
                    let frac = CGFloat((time - seg.startTime) / seg.duration)
                    let x = seg.minX + (seg.maxX - seg.minX) * min(1, max(0, frac))
                    edgeX = max(edgeX, x)
                    break
                } else {
                    break
                }
            }
            return min(textMaxX, edgeX)
        }

        let span = max(0.01, lineEndTime - lineStartTime)
        let frac = min(1, max(0, (time - lineStartTime) / span))
        return textMinX + (textMaxX - textMinX) * CGFloat(frac)
    }
}
