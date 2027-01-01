import SwiftUI
import AppKit
import CoreImage

/// 封面预模糊后台缓存：基于 CGImage 在后台一次性缩放并高斯模糊，杜绝主线程 tiffRepresentation 编码与掉帧
nonisolated enum ArtworkBlurCache {
    private final class ImageBox: @unchecked Sendable {
        let image: NSImage
        init(_ image: NSImage) { self.image = image }
    }

    private static let cache: NSCache<NSString, ImageBox> = {
        let c = NSCache<NSString, ImageBox>()
        c.countLimit = 12
        return c
    }()
    private static let appleMusicCache: NSCache<NSString, ImageBox> = {
        let c = NSCache<NSString, ImageBox>()
        c.countLimit = 12
        return c
    }()
    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func cached(artwork: NSImage, songId: Int) -> NSImage? {
        let key = "\(songId)-\(ObjectIdentifier(artwork).hashValue)" as NSString
        return cache.object(forKey: key)?.image
    }

    static func cachedAppleMusic(artwork: NSImage, songId: Int) -> NSImage? {
        let key = "\(songId)-\(ObjectIdentifier(artwork).hashValue)" as NSString
        return appleMusicCache.object(forKey: key)?.image
    }

    static func loadBlurred(artwork: NSImage, songId: Int) async -> NSImage? {
        let keyString = "\(songId)-\(ObjectIdentifier(artwork).hashValue)"
        let key = keyString as NSString
        if let hit = cache.object(forKey: key)?.image {
            return hit
        }

        // 在主/当前侧安全提取 CGImage，避免后台读取非 Sendable NSImage 状态
        guard let cgSource = artwork.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        let blurredImage: NSImage? = await Task.detached(priority: .userInitiated) {
            let ci = CIImage(cgImage: cgSource)
            let maxSide = max(ci.extent.width, ci.extent.height)
            guard maxSide > 0 else { return nil }
            let scale = 96.0 / maxSide
            let small = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let filtered = small.clampedToExtent()
                .applyingGaussianBlur(sigma: 15)
                .cropped(to: small.extent)
                .applyingFilter("CIColorControls", parameters: [
                    kCIInputSaturationKey: 1.55,
                    kCIInputBrightnessKey: -0.22,
                    kCIInputContrastKey: 1.08
                ])
            guard let cgOut = context.createCGImage(filtered, from: small.extent) else { return nil }
            return NSImage(cgImage: cgOut, size: NSSize(width: small.extent.width, height: small.extent.height))
        }.value

        if let blurredImage {
            cache.setObject(ImageBox(blurredImage), forKey: key)
        }
        return blurredImage
    }

    static func loadAppleMusicBlurred(artwork: NSImage, songId: Int) async -> NSImage? {
        let keyString = "\(songId)-\(ObjectIdentifier(artwork).hashValue)"
        let key = keyString as NSString
        if let hit = appleMusicCache.object(forKey: key)?.image {
            return hit
        }

        guard let cgSource = artwork.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        let blurredImage: NSImage? = await Task.detached(priority: .userInitiated) {
            let avgLuma = estimateAverageLuminance(cgSource)
            let brightness: Double
            if avgLuma > 0.62 {
                brightness = max(-0.36, -(0.20 + (avgLuma - 0.62) * 0.45))
            } else if avgLuma < 0.25 {
                brightness = 0.05
            } else {
                brightness = -0.08
            }

            let ci = CIImage(cgImage: cgSource)
            let maxSide = max(ci.extent.width, ci.extent.height)
            guard maxSide > 0 else { return nil }
            let scale = 96.0 / maxSide
            let small = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let filtered = small.clampedToExtent()
                .applyingGaussianBlur(sigma: 18)
                .cropped(to: small.extent)
                .applyingFilter("CIColorControls", parameters: [
                    kCIInputSaturationKey: 1.85,
                    kCIInputBrightnessKey: brightness,
                    kCIInputContrastKey: 1.12
                ])
            guard let cgOut = context.createCGImage(filtered, from: small.extent) else { return nil }
            return NSImage(cgImage: cgOut, size: NSSize(width: small.extent.width, height: small.extent.height))
        }.value

        if let blurredImage {
            appleMusicCache.setObject(ImageBox(blurredImage), forKey: key)
        }
        return blurredImage
    }

    private static func estimateAverageLuminance(_ cgImage: CGImage) -> Double {
        let size = 16
        var pixels = [UInt8](repeating: 0, count: size * size)
        let graySpace = CGColorSpaceCreateDeviceGray()
        let ok: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress,
                  let ctx = CGContext(
                    data: base,
                    width: size,
                    height: size,
                    bitsPerComponent: 8,
                    bytesPerRow: size,
                    space: graySpace,
                    bitmapInfo: CGImageAlphaInfo.none.rawValue
                  ) else {
                return false
            }
            ctx.interpolationQuality = .low
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))
            return true
        }
        guard ok else { return 0.45 }
        let sum = pixels.reduce(0) { $0 + Int($1) }
        return Double(sum) / Double(pixels.count * 255)
    }
}

// MARK: - 深邃电影感歌词色板（基于封面主色生成染色极深底 + 高饱和氛围光晕）

private struct CinematicLyricsPalette: Equatable {
    let deepTop: Color
    let deepMid: Color
    let deepBottom: Color
    let bloomPrimary: Color
    let bloomSecondary: Color
    let bloomAccent: Color

    static let fallback = CinematicLyricsPalette(
        deepTop: Color(hue: 0.62, saturation: 0.28, brightness: 0.065),
        deepMid: Color(hue: 0.62, saturation: 0.34, brightness: 0.085),
        deepBottom: Color(hue: 0.60, saturation: 0.40, brightness: 0.11),
        bloomPrimary: Color(hue: 0.62, saturation: 0.46, brightness: 0.38),
        bloomSecondary: Color(hue: 0.68, saturation: 0.42, brightness: 0.32),
        bloomAccent: Color(hue: 0.56, saturation: 0.38, brightness: 0.28)
    )

    static func from(_ palette: ArtworkColorPalette) -> CinematicLyricsPalette {
        func hsb(_ color: NSColor) -> (h: CGFloat, s: CGFloat, b: CGFloat) {
            let srgb = color.usingColorSpace(.sRGB) ?? .black
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            srgb.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            return (h, s, b)
        }

        let p = hsb(palette.primary)
        let s = hsb(palette.secondary)
        let a = hsb(palette.accent)
        let isMonochrome = p.s < 0.12

        let deepTop: Color
        let deepMid: Color
        let deepBottom: Color
        let bloomPrimary: Color
        let bloomSecondary: Color
        let bloomAccent: Color

        if isMonochrome {
            deepTop = Color(white: 0.055)
            deepMid = Color(white: 0.075)
            deepBottom = Color(white: 0.10)
            bloomPrimary = Color(white: 0.24)
            bloomSecondary = Color(white: 0.20)
            bloomAccent = Color(white: 0.18)
        } else {
            deepTop = Color(hue: Double(p.h), saturation: Double(min(p.s * 0.65, 0.42)), brightness: 0.065)
            deepMid = Color(hue: Double(p.h), saturation: Double(min(p.s * 0.72, 0.48)), brightness: 0.085)
            deepBottom = Color(hue: Double(p.h), saturation: Double(min(p.s * 0.80, 0.56)), brightness: 0.11)
            bloomPrimary = Color(hue: Double(p.h), saturation: Double(min(max(p.s * 1.15, 0.54), 0.80)), brightness: 0.52)
            bloomSecondary = Color(hue: Double(s.h), saturation: Double(min(max(s.s * 1.10, 0.48), 0.74)), brightness: 0.44)
            bloomAccent = Color(hue: Double(a.h), saturation: Double(min(max(a.s * 1.08, 0.45), 0.72)), brightness: 0.40)
        }

        return CinematicLyricsPalette(
            deepTop: deepTop,
            deepMid: deepMid,
            deepBottom: deepBottom,
            bloomPrimary: bloomPrimary,
            bloomSecondary: bloomSecondary,
            bloomAccent: bloomAccent
        )
    }
}

// MARK: - 静态防色带细噪点纹理（全进程生成一次，播放 0% CPU）

@MainActor
private enum AmbientGrainTexture {
    static let sharedGrainImage: NSImage? = {
        let size = 128
        var pixels = [UInt8](repeating: 0, count: size * size)
        var state: UInt32 = 0xA341_316C
        for i in pixels.indices {
            // xorshift32 确定性伪随机单通道噪点
            state ^= state << 13
            state ^= state >> 17
            state ^= state << 5
            pixels[i] = UInt8(state & 0xFF)
        }

        let graySpace = CGColorSpaceCreateDeviceGray()
        let cgImage: CGImage? = pixels.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress,
                  let ctx = CGContext(
                    data: base,
                    width: size,
                    height: size,
                    bitsPerComponent: 8,
                    bytesPerRow: size,
                    space: graySpace,
                    bitmapInfo: CGImageAlphaInfo.none.rawValue
                  ) else {
                return nil
            }
            return ctx.makeImage()
        }
        guard let cgImage else { return nil }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: size, height: size))
        image.isTemplate = false
        return image
    }()
}

// MARK: - Apple Music 双层反向慢旋 GPU 流光背景（零播放 CPU）

@MainActor
final class AppleMusicBackdropNSView: NSView {
    private let baseSwirlLayer = CALayer()
    private let overlaySwirlLayer = CALayer()
    private var visibilityObserver: NSViewWindowVisibilityObserver?
    private var lastSongId: Int = -1
    private var lastImageID: ObjectIdentifier?
    private var isPlaying = false
    private var isWindowVisible = true

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        let root = CALayer()
        root.masksToBounds = true
        self.layer = root

        baseSwirlLayer.contentsGravity = .resizeAspectFill
        baseSwirlLayer.opacity = 1.0

        overlaySwirlLayer.contentsGravity = .resizeAspectFill
        overlaySwirlLayer.opacity = 0.52

        root.addSublayer(baseSwirlLayer)
        root.addSublayer(overlaySwirlLayer)

        installRotationAnimation(on: baseSwirlLayer, key: "am.base.rotate", duration: 56.0, toValue: Double.pi * 2.0)
        installRotationAnimation(on: overlaySwirlLayer, key: "am.overlay.rotate", duration: 74.0, toValue: -Double.pi * 2.0)

        visibilityObserver = NSViewWindowVisibilityObserver(view: self) { [weak self] visible in
            guard let self else { return }
            self.isWindowVisible = visible
            self.updateAnimationState()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        visibilityObserver?.updateWindowObservers()
        updateAnimationState()
    }

    override func layout() {
        super.layout()
        layoutSwirlLayers()
    }

    private func layoutSwirlLayers() {
        let w = max(bounds.width, 1)
        let h = max(bounds.height, 1)
        let maxDim = max(w, h)
        let center = CGPoint(x: w * 0.5, y: h * 0.5)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let baseSide = maxDim * 1.68
        baseSwirlLayer.bounds = CGRect(x: 0, y: 0, width: baseSide, height: baseSide)
        baseSwirlLayer.position = center

        let overlaySide = maxDim * 1.55
        overlaySwirlLayer.bounds = CGRect(x: 0, y: 0, width: overlaySide, height: overlaySide)
        overlaySwirlLayer.position = center
        CATransaction.commit()
    }

    func update(image: NSImage?, songId: Int, isPlaying: Bool) {
        self.isPlaying = isPlaying
        let imageID = image.map(ObjectIdentifier.init)
        if lastSongId != songId || lastImageID != imageID {
            lastSongId = songId
            lastImageID = imageID
            let cg = image?.cgImage(forProposedRect: nil, context: nil, hints: nil)

            CATransaction.begin()
            let transition = CATransition()
            transition.type = .fade
            transition.duration = 0.9
            transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            baseSwirlLayer.add(transition, forKey: "am.fade")
            overlaySwirlLayer.add(transition, forKey: "am.fade")
            baseSwirlLayer.contents = cg
            overlaySwirlLayer.contents = cg
            CATransaction.commit()
        }
        updateAnimationState()
    }

    private func updateAnimationState() {
        let shouldRun = isPlaying && isWindowVisible && window != nil
        setCALayer(baseSwirlLayer, animating: shouldRun)
        setCALayer(overlaySwirlLayer, animating: shouldRun)
    }

    private func installRotationAnimation(on layer: CALayer, key: String, duration: CFTimeInterval, toValue: Double) {
        let anim = CABasicAnimation(keyPath: "transform.rotation.z")
        anim.fromValue = 0.0
        anim.toValue = toValue
        anim.duration = duration
        anim.repeatCount = .infinity
        anim.isRemovedOnCompletion = false
        anim.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(anim, forKey: key)
    }
}

struct AppleMusicBackdropRepresentable: NSViewRepresentable {
    let image: NSImage?
    let songId: Int
    let isPlaying: Bool

    func makeNSView(context: Context) -> AppleMusicBackdropNSView {
        let view = AppleMusicBackdropNSView()
        view.update(image: image, songId: songId, isPlaying: isPlaying)
        return view
    }

    func updateNSView(_ nsView: AppleMusicBackdropNSView, context: Context) {
        nsView.update(image: image, songId: songId, isPlaying: isPlaying)
    }
}

// MARK: - NSViewRepresentable 桥接 (Coordinator 记忆上次提取状态，避免播/停切态重复色彩采样)

struct FluidAuraRepresentable: NSViewRepresentable {
    let artwork: NSImage?
    let songId: Int
    let isPlaying: Bool

    final class Coordinator {
        var lastSongId: Int = -1
        var lastArtworkID: ObjectIdentifier?
        var cachedPalette: ArtworkColorPalette?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> FluidAuraNSView {
        let view = FluidAuraNSView()
        sync(view, coordinator: context.coordinator)
        return view
    }

    func updateNSView(_ nsView: FluidAuraNSView, context: Context) {
        sync(nsView, coordinator: context.coordinator)
    }

    private func sync(_ view: FluidAuraNSView, coordinator: Coordinator) {
        let artID = artwork.map(ObjectIdentifier.init)
        let palette: ArtworkColorPalette
        if coordinator.lastSongId == songId, coordinator.lastArtworkID == artID, let cached = coordinator.cachedPalette {
            palette = cached
        } else {
            palette = ArtworkColorExtractor.shared.extractPalette(from: artwork, forSongId: songId)
            coordinator.lastSongId = songId
            coordinator.lastArtworkID = artID
            coordinator.cachedPalette = palette
        }
        view.update(palette: palette, songId: songId, isPlaying: isPlaying)
    }
}

/// 歌词页沉浸式背景：支持流光氛围 / 深邃电影感封面 / 深邃纯黑三种风格，零主线程模糊阻塞
struct AmbientMeshGradientView: View {
    @Environment(PlayerManager.self) private var player
    private var styleManager = LyricsStyleManager.shared
    let artwork: NSImage?
    let songId: Int

    @State private var shownBlurred: NSImage?
    @State private var shownAppleMusicBlurred: NSImage?
    @State private var shownPalette: CinematicLyricsPalette = .fallback
    @State private var shownId: Int = -1

    private var artworkTaskKey: String {
        let ptr = artwork.map { ObjectIdentifier($0).hashValue } ?? 0
        return "\(songId)-\(ptr)-\(styleManager.backgroundStyle.rawValue)"
    }

    var body: some View {
        ZStack {
            switch styleManager.backgroundStyle {
            case .pureDark:
                RadialGradient(
                    colors: [
                        Color(red: 0.063, green: 0.071, blue: 0.094),
                        Color(red: 0.027, green: 0.031, blue: 0.047)
                    ],
                    center: .center,
                    startRadius: 120,
                    endRadius: 960
                )

            case .appleMusic:
                GeometryReader { geo in
                    ZStack {
                        // 1. 瞬时色相底板（模糊图就绪前不闪黑）
                        shownPalette.deepMid

                        // 2. 双层反向慢旋的高饱和自适应亮度模糊封面（纯 GPU CoreAnimation）
                        AppleMusicBackdropRepresentable(
                            image: shownAppleMusicBlurred,
                            songId: shownId,
                            isPlaying: player.isPlaying
                        )
                        .frame(width: geo.size.width, height: geo.size.height)

                        // 3. 柔和平衡阅读暗幕：保留色彩饱满度同时确保歌词通透清晰
                        LinearGradient(
                            stops: [
                                .init(color: Color.black.opacity(0.22), location: 0.0),
                                .init(color: Color.black.opacity(0.14), location: 0.50),
                                .init(color: Color.black.opacity(0.26), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: Color.black.opacity(0.14), location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )

                        // 4. 静态细噪点，消除高饱和渐变断层
                        if let grain = AmbientGrainTexture.sharedGrainImage {
                            Image(nsImage: grain)
                                .resizable(resizingMode: .tile)
                                .frame(width: geo.size.width, height: geo.size.height)
                                .opacity(0.028)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                }

            case .staticArtwork, .dynamicAura:
                GeometryReader { geo in
                    let maxDim = max(geo.size.width, geo.size.height, 640)

                    ZStack {
                        // 1. 随封面色相染色的极深底，杜绝浅色封面发灰/死黑
                        LinearGradient(
                            colors: [
                                shownPalette.deepTop,
                                shownPalette.deepMid,
                                shownPalette.deepBottom
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        // 2. 低权重高饱和模糊封面肌理，保留摄影层次
                        if let blurred = shownBlurred {
                            Image(nsImage: blurred)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: geo.size.width, height: geo.size.height)
                                .scaleEffect(1.38)
                                .opacity(0.22)
                                .id(shownId)
                                .transition(.opacity)
                        }

                        if styleManager.backgroundStyle == .dynamicAura {
                            // 动态流光沿用同一套深色电影感底色，避免发白发灰
                            FluidAuraRepresentable(
                                artwork: artwork,
                                songId: songId,
                                isPlaying: player.isPlaying
                            )
                            .opacity(0.38)

                            RadialGradient(
                                colors: [
                                    shownPalette.bloomPrimary.opacity(0.22),
                                    Color.clear
                                ],
                                center: UnitPoint(x: 0.84, y: 0.88),
                                startRadius: 10,
                                endRadius: maxDim * 0.68
                            )
                        } else {
                            // 3. 非对称高饱和氛围光团（右下主光 + 左侧封面光晕 + 左下辅光）
                            RadialGradient(
                                colors: [
                                    shownPalette.bloomPrimary.opacity(0.48),
                                    shownPalette.bloomPrimary.opacity(0.18),
                                    Color.clear
                                ],
                                center: UnitPoint(x: 0.84, y: 0.88),
                                startRadius: 10,
                                endRadius: maxDim * 0.72
                            )

                            RadialGradient(
                                colors: [
                                    shownPalette.bloomSecondary.opacity(0.30),
                                    shownPalette.bloomSecondary.opacity(0.10),
                                    Color.clear
                                ],
                                center: UnitPoint(x: 0.24, y: 0.48),
                                startRadius: 10,
                                endRadius: maxDim * 0.56
                            )

                            RadialGradient(
                                colors: [
                                    shownPalette.bloomAccent.opacity(0.22),
                                    Color.clear
                                ],
                                center: UnitPoint(x: 0.12, y: 0.88),
                                startRadius: 10,
                                endRadius: maxDim * 0.50
                            )
                        }

                        // 4. 左亮衬封面 / 右暗托歌词的横向暗幕分离
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: Color.black.opacity(0.10), location: 0.48),
                                .init(color: Color.black.opacity(0.24), location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )

                        // 5. 上下柔和暗角，保证顶栏与底部留白舒适通透
                        LinearGradient(
                            stops: [
                                .init(color: Color.black.opacity(0.34), location: 0.0),
                                .init(color: .clear, location: 0.36),
                                .init(color: .clear, location: 0.68),
                                .init(color: Color.black.opacity(0.30), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        // 6. 静态细噪点纹理，消除深色大渐变色带断层
                        if let grain = AmbientGrainTexture.sharedGrainImage {
                            Image(nsImage: grain)
                                .resizable(resizingMode: .tile)
                                .frame(width: geo.size.width, height: geo.size.height)
                                .opacity(0.032)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .ignoresSafeArea()
        .clipped()
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.9), value: shownId)
        .animation(.easeInOut(duration: 0.4), value: styleManager.backgroundStyle)
        .task(id: artworkTaskKey) {
            guard styleManager.backgroundStyle != .pureDark else { return }
            guard let artwork else {
                // 切歌加载新封面期间保留上一首背景，避免先闪回 fallback 再二次过渡重绘
                if songId == 0 {
                    shownPalette = .fallback
                }
                return
            }

            let extracted = ArtworkColorExtractor.shared.extractPalette(from: artwork, forSongId: songId)
            let nextPalette = CinematicLyricsPalette.from(extracted)

            if styleManager.backgroundStyle == .appleMusic {
                if let hit = ArtworkBlurCache.cachedAppleMusic(artwork: artwork, songId: songId) {
                    if shownId != songId || shownAppleMusicBlurred !== hit || shownPalette != nextPalette {
                        shownPalette = nextPalette
                        shownAppleMusicBlurred = hit
                        shownId = songId
                    }
                    return
                }
                let rendered = await ArtworkBlurCache.loadAppleMusicBlurred(artwork: artwork, songId: songId)
                guard !Task.isCancelled, let rendered else { return }
                shownPalette = nextPalette
                shownAppleMusicBlurred = rendered
                shownId = songId
            } else {
                if let hit = ArtworkBlurCache.cached(artwork: artwork, songId: songId) {
                    if shownId != songId || shownBlurred !== hit || shownPalette != nextPalette {
                        shownPalette = nextPalette
                        shownBlurred = hit
                        shownId = songId
                    }
                    return
                }

                let rendered = await ArtworkBlurCache.loadBlurred(artwork: artwork, songId: songId)
                guard !Task.isCancelled, let rendered else { return }
                shownPalette = nextPalette
                shownBlurred = rendered
                shownId = songId
            }
        }
    }
}
