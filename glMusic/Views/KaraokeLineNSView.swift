import SwiftUI
import AppKit
import QuartzCore
import Metal
import Accelerate

/// 基于 AppKit TextKit + Metal 液态水波着色器的逐字歌词渲染器
/// 将 60fps 水波起伏、波谷散焦模糊、已唱浮起与纯白波前扫光完全脱离 SwiftUI `AttributeGraph` 与 `LazyVStackLayout`
/// 仅在播放且窗口可见时驱动 CADisplayLink，暂停/遮挡时 0% GPU/CPU 开销
struct KaraokeLineRepresentable: NSViewRepresentable {
    let line: LyricLine
    let fontSize: CGFloat
    let textAlignment: TextAlignment
    let inactiveColor: Color
    let accentColor: Color
    let player: PlayerManager

    func makeNSView(context: Context) -> KaraokeLineNSView {
        let view = KaraokeLineNSView()
        view.configure(
            line: line,
            fontSize: fontSize,
            textAlignment: textAlignment,
            inactiveColor: NSColor(inactiveColor),
            accentColor: NSColor(accentColor),
            player: player
        )
        return view
    }

    func updateNSView(_ nsView: KaraokeLineNSView, context: Context) {
        nsView.configure(
            line: line,
            fontSize: fontSize,
            textAlignment: textAlignment,
            inactiveColor: NSColor(inactiveColor),
            accentColor: NSColor(accentColor),
            player: player
        )
    }

    static func dismantleNSView(_ nsView: KaraokeLineNSView, coordinator: ()) {
        nsView.detachFromPlayer()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: KaraokeLineNSView, context: Context) -> CGSize? {
        let targetWidth = proposal.width ?? 520
        guard targetWidth.isFinite, targetWidth > 1 else {
            return CGSize(
                width: 520,
                height: KaraokeLineNSView.measureHeight(
                    text: line.text,
                    fontSize: fontSize,
                    textAlignment: textAlignment,
                    maxWidth: 520
                )
            )
        }
        let h = KaraokeLineNSView.measureHeight(
            text: nsView.combinedText(for: line),
            fontSize: fontSize,
            textAlignment: textAlignment,
            maxWidth: targetWidth
        )
        return CGSize(width: targetWidth, height: h)
    }
}

// MARK: - Swift ↔ Metal Uniform Layout (严格 16 字节对齐，总长 448 字节)

struct WaterWaveRowUniform {
    /// x: minX, y: maxX, z: minY, w: maxY（点坐标，含 topPadding 偏移）
    var rect: SIMD4<Float> = .zero
    /// x: sweepX, y: exitOffset, z: rowWaveAmp (0..1), w: rowHasStarted (0..1)
    var sweep: SIMD4<Float> = .zero
    /// x: ownTopY, y: ownBottomY（包裹换行时的垂直归属边界，防止跨行串色）, z/w: 预留
    var bounds: SIMD4<Float> = .zero
}

struct WaterWaveUniforms {
    var viewSize: SIMD2<Float> = .zero
    var fontSize: Float = 24
    var waveTime: Float = 0
    var rowCount: Int32 = 0
    var pad0: Int32 = 0
    var pad1: Int32 = 0
    var pad2: Int32 = 0
    var inactiveColor: SIMD4<Float> = .zero
    var trailColor: SIMD4<Float> = .zero
    var rows: (
        WaterWaveRowUniform, WaterWaveRowUniform, WaterWaveRowUniform, WaterWaveRowUniform,
        WaterWaveRowUniform, WaterWaveRowUniform, WaterWaveRowUniform, WaterWaveRowUniform
    ) = (
        WaterWaveRowUniform(), WaterWaveRowUniform(), WaterWaveRowUniform(), WaterWaveRowUniform(),
        WaterWaveRowUniform(), WaterWaveRowUniform(), WaterWaveRowUniform(), WaterWaveRowUniform()
    )
}

// MARK: - Shared Metal Pipeline (全进程编译一次)

@MainActor
final class KaraokeWaterWaveMetalPipeline {
    static let shared: KaraokeWaterWaveMetalPipeline? = KaraokeWaterWaveMetalPipeline()

    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let pipelineState: MTLRenderPipelineState
    let samplerState: MTLSamplerState

    private static let shaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct WaterWaveRowUniform {
        float4 rect;
        float4 sweep;
        float4 bounds;
    };

    struct WaterWaveUniforms {
        float2 viewSize;
        float fontSize;
        float waveTime;
        int rowCount;
        int pad0;
        int pad1;
        int pad2;
        float4 inactiveColor;
        float4 trailColor;
        WaterWaveRowUniform rows[8];
    };

    struct VertexOut {
        float4 position [[position]];
        float2 uv;
    };

    vertex VertexOut waterWaveVertex(uint vid [[vertex_id]]) {
        const float2 positions[4] = {
            float2(-1.0,  1.0),
            float2( 1.0,  1.0),
            float2(-1.0, -1.0),
            float2( 1.0, -1.0)
        };
        const float2 uvs[4] = {
            float2(0.0, 0.0),
            float2(1.0, 0.0),
            float2(0.0, 1.0),
            float2(1.0, 1.0)
        };
        VertexOut out;
        out.position = float4(positions[vid], 0.0, 1.0);
        out.uv = uvs[vid];
        return out;
    }

    fragment float4 waterWaveFragment(
        VertexOut in [[stage_in]],
        constant WaterWaveUniforms& uniforms [[buffer(0)]],
        texture2d<float, access::sample> sharpTex [[texture(0)]],
        texture2d<float, access::sample> blurTex [[texture(1)]],
        sampler samp [[sampler(0)]]
    ) {
        float2 pos = in.uv * uniforms.viewSize;
        int count = clamp(uniforms.rowCount, 0, 8);
        int ownerIdx = -1;
        for (int i = 0; i < count; ++i) {
            float topY = uniforms.rows[i].bounds.x;
            float botY = uniforms.rows[i].bounds.y;
            if (pos.y >= topY && pos.y < botY) {
                ownerIdx = i;
                break;
            }
        }
        if (ownerIdx < 0) {
            return float4(0.0);
        }

        WaterWaveRowUniform row = uniforms.rows[ownerIdx];
        float fontSize = max(uniforms.fontSize, 8.0);
        float rowMinX = row.rect.x;
        float rowMaxX = row.rect.y;
        float rowMinY = row.rect.z;
        float rowMaxY = row.rect.w;
        float sweepX = row.sweep.x;
        float exitOffset = row.sweep.y;
        float rowWaveAmp = row.sweep.z;

        float dx = pos.x - sweepX;
        bool notStarted = (sweepX <= rowMinX + 0.2);
        bool finished = (sweepX >= rowMaxX - 0.5);

        float trailReveal;
        float unsungWaveMask;
        if (notStarted) {
            trailReveal = 0.0;
            unsungWaveMask = 1.0;
        } else if (finished) {
            trailReveal = 1.0;
            unsungWaveMask = 0.0;
        } else {
            trailReveal = 1.0 - smoothstep(-fontSize * 0.28, fontSize * 0.28, dx);
            unsungWaveMask = smoothstep(-fontSize * 0.35, fontSize * 1.65, dx);
        }

        // 1. 连续行波液态变形（底部稳固，顶部随正弦波起伏；波谷轻度横波折射）
        float waterAmp = rowWaveAmp * unsungWaveMask;
        float wavelength = max(fontSize * 9.5, 220.0);
        float phase = (pos.x / wavelength) * 6.2831853 - uniforms.waveTime * 2.4;
        float wave01 = 0.5 - 0.5 * cos(phase);
        float effectiveTrough = waterAmp * wave01;

        float scaleY = 1.0 - 0.24 * effectiveTrough;
        float liftOffset = -trailReveal * (fontSize * 0.11);
        float xRipple = sin(phase + 0.8) * (fontSize * 0.045) * waterAmp;
        float anchorY = mix(rowMinY, rowMaxY, 0.92);

        float srcX = pos.x + xRipple;
        float srcY = anchorY + ((pos.y - liftOffset) - anchorY) / scaleY;
        if (srcY < row.bounds.x || srcY > row.bounds.y) {
            return float4(0.0);
        }

        float2 srcUV = float2(srcX, srcY) / uniforms.viewSize;

        // 2. 双纹理（锐利 + 单次 vImage 预模糊）按波谷深度实时混合
        float sharpA = sharpTex.sample(samp, srcUV).r;
        float blurA = blurTex.sample(samp, srcUV).r;
        float blurMix = clamp(effectiveTrough * 0.95 + waterAmp * 0.10, 0.0, 1.0);
        float alpha = mix(sharpA, blurA, blurMix);

        // 3. 三段式色彩：未唱低对比度灰字 → 纯白高光波前 → 饱和通透主题色拖尾
        float bandWidth = max(fontSize * 2.3, 52.0);
        float headX = sweepX + exitOffset;
        float u = (pos.x - (headX - bandWidth * 0.88)) / bandWidth;
        float whitePeak = smoothstep(0.0, 0.72, u) * (1.0 - smoothstep(0.84, 1.0, u));
        float entryFade = clamp((sweepX - rowMinX) / 8.0, 0.0, 1.0);
        float exitGate = (exitOffset < bandWidth - 0.5) ? 1.0 : 0.0;
        float rowClip = smoothstep(rowMinX - 2.0, rowMinX + 1.0, pos.x) * (1.0 - smoothstep(rowMaxX - 1.0, rowMaxX + 2.0, pos.x));
        whitePeak *= entryFade * exitGate * rowClip;

        float3 baseRGB = mix(uniforms.inactiveColor.rgb, uniforms.trailColor.rgb, trailReveal);
        float3 rgb = mix(baseRGB, float3(1.0), whitePeak);
        float baseOpacity = mix(uniforms.inactiveColor.a, 1.0, max(trailReveal, whitePeak * 0.95));
        float troughDim = 1.0 - 0.16 * effectiveTrough;
        float finalAlpha = clamp(alpha * baseOpacity * troughDim, 0.0, 1.0);

        return float4(rgb * finalAlpha, finalAlpha);
    }
    """

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: Self.shaderSource, options: nil),
              let vertexFunc = library.makeFunction(name: "waterWaveVertex"),
              let fragmentFunc = library.makeFunction(name: "waterWaveFragment") else {
            return nil
        }

        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vertexFunc
        desc.fragmentFunction = fragmentFunc
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        desc.colorAttachments[0].isBlendingEnabled = false

        guard let pipeline = try? device.makeRenderPipelineState(descriptor: desc) else {
            return nil
        }

        let sampDesc = MTLSamplerDescriptor()
        sampDesc.minFilter = .linear
        sampDesc.magFilter = .linear
        sampDesc.mipFilter = .notMipmapped
        sampDesc.sAddressMode = .clampToZero
        sampDesc.tAddressMode = .clampToZero

        guard let sampler = device.makeSamplerState(descriptor: sampDesc) else {
            return nil
        }

        self.device = device
        self.commandQueue = queue
        self.pipelineState = pipeline
        self.samplerState = sampler
    }
}

// MARK: - DisplayLink Weak Proxy (防止 retain cycle)

@MainActor
private final class DisplayLinkProxy: NSObject {
    weak var owner: KaraokeLineNSView?

    init(owner: KaraokeLineNSView) {
        self.owner = owner
    }

    @objc func tick(_ link: CADisplayLink) {
        owner?.handleDisplayLinkTick(link)
    }
}

// MARK: - KaraokeLineNSView

@MainActor
final class KaraokeLineNSView: NSView {
    private struct WordSegment {
        let minX: CGFloat
        let maxX: CGFloat
        let startTime: TimeInterval
        let duration: TimeInterval
    }

    private struct VisualRow {
        let minY: CGFloat
        let maxY: CGFloat
        let minX: CGFloat
        let maxX: CGFloat
        let ownTopY: CGFloat
        let ownBottomY: CGFloat
        let endTime: TimeInterval
        let rowWaveAmp: Float
        let segments: [WordSegment]
    }

    private struct HeightCacheKey: Hashable {
        let text: String
        let fontSizeTenths: Int
        let alignmentTag: Int
        let widthHalves: Int
    }

    private static var heightCache: [HeightCacheKey: CGFloat] = [:]
    private static let topPadding: CGFloat = 5.0
    private static let bottomPadding: CGFloat = 4.0
    private static let wavefrontExitDuration: TimeInterval = 0.24
    private static let maxRows = 8

    override var isFlipped: Bool { true }

    private let metalPipeline = KaraokeWaterWaveMetalPipeline.shared
    private var metalLayer: CAMetalLayer?
    private var fallbackLayer: CALayer?
    private let renderPassDescriptor: MTLRenderPassDescriptor = {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        return pass
    }()

    private var sharpMaskTexture: MTLTexture?
    private var blurredMaskTexture: MTLTexture?
    private var visualRows: [VisualRow] = []

    private var currentLineId: UUID?
    private var currentLine: LyricLine?
    private var currentFontSize: CGFloat = 24
    private var currentAlignment: TextAlignment = .leading
    private var currentInactiveColor: NSColor = .white.withAlphaComponent(0.36)
    private var currentAccentColor: NSColor = .white
    private var cachedInactiveVec: SIMD4<Float> = SIMD4(1, 1, 1, 0.36)
    private var cachedTrailVec: SIMD4<Float> = SIMD4(1, 1, 1, 1)

    private var lastRenderedWidth: CGFloat = 0
    private var lastRenderedScale: CGFloat = 0
    private var currentRenderSize: CGSize = .zero
    private var needsTextureRebuild = true

    private weak var player: PlayerManager?
    private var tickToken: UUID?
    private var displayLink: CADisplayLink?
    private var displayLinkProxy: DisplayLinkProxy?

    private var anchorLyricTime: TimeInterval = 0
    private var anchorHostTime: CFTimeInterval = 0
    private var anchorIsPlaying: Bool = false
    private var isWindowVisible: Bool = true
    private var visibilityObserver: NSViewWindowVisibilityObserver?
    private var waveTime: Float = 0
    private var lastFrameHostTime: CFTimeInterval = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        if let pipeline = metalPipeline {
            let mLayer = CAMetalLayer()
            mLayer.device = pipeline.device
            mLayer.pixelFormat = .bgra8Unorm
            mLayer.isOpaque = false
            mLayer.framebufferOnly = true
            mLayer.presentsWithTransaction = false
            mLayer.contentsGravity = .topLeft
            mLayer.backgroundColor = CGColor.clear
            self.layer = mLayer
            self.metalLayer = mLayer
        } else {
            let root = CALayer()
            root.contentsGravity = .topLeft
            root.masksToBounds = false
            self.layer = root
            self.fallbackLayer = root
        }

        self.visibilityObserver = NSViewWindowVisibilityObserver(view: self) { [weak self] visible in
            guard let self else { return }
            self.isWindowVisible = visible
            if visible && self.anchorIsPlaying {
                self.lastFrameHostTime = CACurrentMediaTime()
            }
            self.updateDisplayLinkPausedState()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        visibilityObserver?.updateWindowObservers()
        if window != nil {
            attachToPlayerIfNeeded()
            startDisplayLinkIfNeeded()
            if bounds.width > 1 {
                rebuildIfNeeded(width: bounds.width)
            }
            if let player {
                syncPlaybackAnchor(effectiveTime: player.liveLyricTime(), isPlaying: player.isPlaying)
            }
            renderCurrentFrame(at: effectiveRenderTime())
        } else {
            stopDisplayLink()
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

    func combinedText(for line: LyricLine) -> String {
        line.words.isEmpty ? line.text : line.words.map(\.text).joined()
    }

    func configure(
        line: LyricLine,
        fontSize: CGFloat,
        textAlignment: TextAlignment,
        inactiveColor: NSColor,
        accentColor: NSColor,
        player: PlayerManager
    ) {
        let contentChanged = currentLineId != line.id
            || currentLine?.words.count != line.words.count
            || abs(currentFontSize - fontSize) > 0.1
            || currentAlignment != textAlignment
            || !colorsEqual(currentInactiveColor, inactiveColor)
            || !colorsEqual(currentAccentColor, accentColor)

        self.currentLineId = line.id
        self.currentLine = line
        self.currentFontSize = fontSize
        self.currentAlignment = textAlignment
        self.currentInactiveColor = inactiveColor
        self.currentAccentColor = accentColor
        self.cachedInactiveVec = colorToVec4(inactiveColor)
        self.cachedTrailVec = colorToVec4(vividThemeTrailColor(accentColor))
        self.player = player

        attachToPlayerIfNeeded()
        startDisplayLinkIfNeeded()

        if contentChanged {
            needsTextureRebuild = true
        }

        if bounds.width > 1 {
            rebuildIfNeeded(width: bounds.width)
        }
        syncPlaybackAnchor(effectiveTime: player.liveLyricTime(), isPlaying: player.isPlaying)
        if contentChanged || !anchorIsPlaying {
            renderCurrentFrame(at: effectiveRenderTime())
        }
    }

    private func attachToPlayerIfNeeded() {
        guard tickToken == nil, let player else { return }
        tickToken = player.addKaraokeTickHandler { [weak self] effectiveTime in
            guard let self else { return }
            self.syncPlaybackAnchor(effectiveTime: effectiveTime, isPlaying: self.player?.isPlaying ?? false)
        }
    }

    func detachFromPlayer() {
        stopDisplayLink()
        if let token = tickToken {
            player?.removeKaraokeTickHandler(token)
            tickToken = nil
        }
    }

    private func updateDisplayLinkPausedState() {
        displayLink?.isPaused = !(anchorIsPlaying && isWindowVisible)
    }

    private func startDisplayLinkIfNeeded() {
        guard window != nil, metalLayer != nil, displayLink == nil else { return }
        let proxy = DisplayLinkProxy(owner: self)
        let link = displayLink(target: proxy, selector: #selector(DisplayLinkProxy.tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
        link.isPaused = !(anchorIsPlaying && isWindowVisible)
        link.add(to: .main, forMode: .common)
        self.displayLinkProxy = proxy
        self.displayLink = link
        self.lastFrameHostTime = CACurrentMediaTime()
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        displayLinkProxy = nil
    }

    private func syncPlaybackAnchor(effectiveTime: TimeInterval, isPlaying: Bool) {
        let wasPlaying = anchorIsPlaying
        anchorLyricTime = effectiveTime
        anchorHostTime = CACurrentMediaTime()
        anchorIsPlaying = isPlaying
        updateDisplayLinkPausedState()

        if isPlaying && !wasPlaying {
            lastFrameHostTime = anchorHostTime
        }
        if !isPlaying {
            renderCurrentFrame(at: effectiveTime)
        }
    }

    private func effectiveRenderTime() -> TimeInterval {
        guard anchorIsPlaying else { return anchorLyricTime }
        let dt = min(0.12, max(0, CACurrentMediaTime() - anchorHostTime))
        return anchorLyricTime + dt
    }

    fileprivate func handleDisplayLinkTick(_ link: CADisplayLink) {
        guard let window, window.occlusionState.contains(.visible) else {
            lastFrameHostTime = CACurrentMediaTime()
            return
        }
        let now = CACurrentMediaTime()
        if anchorIsPlaying {
            let dt = Float(min(0.05, max(0, now - lastFrameHostTime)))
            waveTime += dt
        }
        lastFrameHostTime = now
        renderCurrentFrame(at: effectiveRenderTime())
    }

    // MARK: - Static Height Measurement

    static func measureHeight(
        text: String,
        fontSize: CGFloat,
        textAlignment: TextAlignment,
        maxWidth: CGFloat
    ) -> CGFloat {
        guard !text.isEmpty, maxWidth > 1 else {
            return ceil(fontSize * 1.25) + topPadding + bottomPadding
        }
        let alignmentTag: Int
        switch textAlignment {
        case .center: alignmentTag = 1
        case .trailing: alignmentTag = 2
        default: alignmentTag = 0
        }
        let key = HeightCacheKey(
            text: text,
            fontSizeTenths: Int((fontSize * 10).rounded()),
            alignmentTag: alignmentTag,
            widthHalves: Int((maxWidth * 2).rounded())
        )
        if let cached = heightCache[key] {
            return cached
        }
        let (storage, layoutManager, container) = makeTextKitStack(
            text: text,
            fontSize: fontSize,
            textAlignment: textAlignment,
            maxWidth: maxWidth,
            color: .white
        )
        _ = storage
        layoutManager.ensureLayout(for: container)
        let used = layoutManager.usedRect(for: container)
        let height = max(ceil(fontSize * 1.25), ceil(used.height)) + topPadding + bottomPadding
        if heightCache.count >= 64 {
            heightCache.removeAll(keepingCapacity: true)
        }
        heightCache[key] = height
        return height
    }

    private static func makeTextKitStack(
        text: String,
        fontSize: CGFloat,
        textAlignment: TextAlignment,
        maxWidth: CGFloat,
        color: NSColor
    ) -> (NSTextStorage, NSLayoutManager, NSTextContainer) {
        let paragraph = NSMutableParagraphStyle()
        switch textAlignment {
        case .center: paragraph.alignment = .center
        case .trailing: paragraph.alignment = .right
        default: paragraph.alignment = .left
        }
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = max(6, fontSize * 0.22)

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .semibold),
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        let storage = NSTextStorage(string: text, attributes: attrs)
        let layoutManager = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: maxWidth, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)
        return (storage, layoutManager, container)
    }

    // MARK: - One-Shot R8Unorm Sharp + vImage Blurred Mask Baking

    private func rebuildIfNeeded(width: CGFloat) {
        guard let line = currentLine else { return }
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        guard needsTextureRebuild || abs(width - lastRenderedWidth) > 0.5 || abs(scale - lastRenderedScale) > 0.05 else {
            return
        }

        needsTextureRebuild = false
        lastRenderedWidth = width
        lastRenderedScale = scale

        let text = combinedText(for: line)
        let (storage, layoutManager, container) = Self.makeTextKitStack(
            text: text,
            fontSize: currentFontSize,
            textAlignment: currentAlignment,
            maxWidth: width,
            color: .white
        )
        layoutManager.ensureLayout(for: container)
        let used = layoutManager.usedRect(for: container)
        let renderHeight = max(ceil(currentFontSize * 1.25), ceil(used.height)) + Self.topPadding + Self.bottomPadding
        let renderSize = CGSize(width: ceil(width), height: renderHeight)
        self.currentRenderSize = renderSize

        let newRows = buildVisualRows(
            words: line.words,
            storageLength: storage.length,
            layoutManager: layoutManager,
            container: container,
            renderHeight: renderHeight
        )
        self.visualRows = newRows

        if let pipeline = metalPipeline, let mLayer = metalLayer {
            let pxW = max(1, Int((renderSize.width * scale).rounded(.up)))
            let pxH = max(1, Int((renderSize.height * scale).rounded(.up)))

            mLayer.contentsScale = scale
            mLayer.drawableSize = CGSize(width: pxW, height: pxH)

            let textures = makeSharpAndBlurredTextures(
                device: pipeline.device,
                layoutManager: layoutManager,
                container: container,
                pxW: pxW,
                pxH: pxH,
                scale: scale
            )
            self.sharpMaskTexture = textures?.0
            self.blurredMaskTexture = textures?.1
            renderCurrentFrame(at: effectiveRenderTime())
        } else if let fallback = fallbackLayer {
            let img = renderFallbackStaticImage(
                layoutManager: layoutManager,
                container: container,
                size: renderSize,
                scale: scale,
                color: vividThemeTrailColor(currentAccentColor)
            )
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            fallback.frame = CGRect(origin: .zero, size: renderSize)
            fallback.contentsScale = scale
            fallback.contents = img
            CATransaction.commit()
        }
    }

    private static var reusedSharpBuffer: [UInt8] = []
    private static var reusedScratchBuffer: [UInt8] = []
    private static var reusedBlurredBuffer: [UInt8] = []

    private static func ensureCapacity(_ buffer: inout [UInt8], minCount: Int) {
        if buffer.count < minCount {
            buffer = [UInt8](repeating: 0, count: minCount)
        }
    }

    private func makeSharpAndBlurredTextures(
        device: MTLDevice,
        layoutManager: NSLayoutManager,
        container: NSTextContainer,
        pxW: Int,
        pxH: Int,
        scale: CGFloat
    ) -> (MTLTexture, MTLTexture)? {
        let byteCount = pxW * pxH
        Self.ensureCapacity(&Self.reusedSharpBuffer, minCount: byteCount)
        Self.ensureCapacity(&Self.reusedScratchBuffer, minCount: byteCount)
        Self.ensureCapacity(&Self.reusedBlurredBuffer, minCount: byteCount)

        let graySpace = CGColorSpaceCreateDeviceGray()

        let drawn: Bool = Self.reusedSharpBuffer.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress,
                  let ctx = CGContext(
                    data: base,
                    width: pxW,
                    height: pxH,
                    bitsPerComponent: 8,
                    bytesPerRow: pxW,
                    space: graySpace,
                    bitmapInfo: CGImageAlphaInfo.none.rawValue
                  ) else {
                return false
            }

            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))

            ctx.translateBy(x: 0, y: CGFloat(pxH))
            ctx.scaleBy(x: scale, y: -scale)

            let glyphRange = layoutManager.glyphRange(for: container)
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsCtx
            layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: CGPoint(x: 0, y: Self.topPadding))
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        guard drawn else { return nil }

        // 2-pass ping-pong vImageBoxConvolve_Planar8（离线一次烘焙波谷散焦模糊纹理）
        let rawKernel = max(3, Int(round(2.4 * scale)))
        let kernelSize = UInt32(rawKernel | 1)

        let blurOK = boxBlurPlanar8(src: Self.reusedSharpBuffer, dst: &Self.reusedScratchBuffer, width: pxW, height: pxH, kernel: kernelSize)
            && boxBlurPlanar8(src: Self.reusedScratchBuffer, dst: &Self.reusedBlurredBuffer, width: pxW, height: pxH, kernel: kernelSize)

        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r8Unorm,
            width: pxW,
            height: pxH,
            mipmapped: false
        )
        texDesc.usage = [.shaderRead]

        guard let sharpTex = device.makeTexture(descriptor: texDesc),
              let blurTex = device.makeTexture(descriptor: texDesc) else {
            return nil
        }

        let region = MTLRegionMake2D(0, 0, pxW, pxH)
        Self.reusedSharpBuffer.withUnsafeBytes { ptr in
            if let base = ptr.baseAddress {
                sharpTex.replace(region: region, mipmapLevel: 0, withBytes: base, bytesPerRow: pxW)
                if !blurOK {
                    blurTex.replace(region: region, mipmapLevel: 0, withBytes: base, bytesPerRow: pxW)
                }
            }
        }
        if blurOK {
            Self.reusedBlurredBuffer.withUnsafeBytes { ptr in
                if let base = ptr.baseAddress {
                    blurTex.replace(region: region, mipmapLevel: 0, withBytes: base, bytesPerRow: pxW)
                }
            }
        }

        return (sharpTex, blurTex)
    }

    private func boxBlurPlanar8(
        src: [UInt8],
        dst: inout [UInt8],
        width: Int,
        height: Int,
        kernel: UInt32
    ) -> Bool {
        var err: vImage_Error = kvImageNoError
        src.withUnsafeBytes { srcRaw in
            dst.withUnsafeMutableBytes { dstRaw in
                guard let srcBase = srcRaw.baseAddress, let dstBase = dstRaw.baseAddress else {
                    err = kvImageNullPointerArgument
                    return
                }
                var srcBuf = vImage_Buffer(
                    data: UnsafeMutableRawPointer(mutating: srcBase),
                    height: vImagePixelCount(height),
                    width: vImagePixelCount(width),
                    rowBytes: width
                )
                var dstBuf = vImage_Buffer(
                    data: dstBase,
                    height: vImagePixelCount(height),
                    width: vImagePixelCount(width),
                    rowBytes: width
                )
                err = vImageBoxConvolve_Planar8(
                    &srcBuf,
                    &dstBuf,
                    nil,
                    0,
                    0,
                    kernel,
                    kernel,
                    0,
                    vImage_Flags(kvImageBackgroundColorFill)
                )
            }
        }
        return err == kvImageNoError
    }

    private func renderFallbackStaticImage(
        layoutManager: NSLayoutManager,
        container: NSTextContainer,
        size: CGSize,
        scale: CGFloat,
        color: NSColor
    ) -> CGImage? {
        let pxW = max(1, Int((size.width * scale).rounded(.up)))
        let pxH = max(1, Int((size.height * scale).rounded(.up)))
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: pxW * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.translateBy(x: 0, y: CGFloat(pxH))
        ctx.scaleBy(x: scale, y: -scale)

        let glyphRange = layoutManager.glyphRange(for: container)
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: CGPoint(x: 0, y: Self.topPadding))
        NSGraphicsContext.restoreGraphicsState()

        ctx.setBlendMode(.sourceIn)
        let srgb = color.usingColorSpace(.sRGB) ?? .white
        ctx.setFillColor(srgb.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        return ctx.makeImage()
    }

    private func buildVisualRows(
        words: [LyricWord],
        storageLength: Int,
        layoutManager: NSLayoutManager,
        container: NSTextContainer,
        renderHeight: CGFloat
    ) -> [VisualRow] {
        guard storageLength > 0 else { return [] }

        struct TempRow {
            var minY: CGFloat
            var maxY: CGFloat
            var minX: CGFloat
            var maxX: CGFloat
            var segments: [WordSegment]
        }

        var rows: [TempRow] = []
        var utf16Cursor = 0

        for word in words {
            let wordLen = (word.text as NSString).length
            defer { utf16Cursor += wordLen }
            guard wordLen > 0, utf16Cursor < storageLength else { continue }
            let clampedLen = min(wordLen, storageLength - utf16Cursor)
            let charRange = NSRange(location: utf16Cursor, length: clampedLen)
            let glyphRange = layoutManager.glyphRange(forCharacterRange: charRange, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { continue }

            layoutManager.enumerateEnclosingRects(
                forGlyphRange: glyphRange,
                withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                in: container
            ) { rect, _ in
                guard rect.width > 0.1, rect.height > 0.1 else { return }
                let seg = WordSegment(
                    minX: rect.minX,
                    maxX: rect.maxX,
                    startTime: word.time,
                    duration: max(0.01, word.duration)
                )
                let shiftedMinY = rect.minY + Self.topPadding
                let shiftedMaxY = rect.maxY + Self.topPadding
                let shiftedMidY = (shiftedMinY + shiftedMaxY) * 0.5

                if let idx = rows.firstIndex(where: { abs(($0.minY + $0.maxY) * 0.5 - shiftedMidY) < rect.height * 0.55 }) {
                    rows[idx].minY = min(rows[idx].minY, shiftedMinY)
                    rows[idx].maxY = max(rows[idx].maxY, shiftedMaxY)
                    rows[idx].minX = min(rows[idx].minX, rect.minX)
                    rows[idx].maxX = max(rows[idx].maxX, rect.maxX)
                    rows[idx].segments.append(seg)
                } else {
                    rows.append(TempRow(
                        minY: shiftedMinY,
                        maxY: shiftedMaxY,
                        minX: rect.minX,
                        maxX: rect.maxX,
                        segments: [seg]
                    ))
                }
            }
        }

        rows.sort { $0.minY < $1.minY }
        if rows.count > Self.maxRows {
            rows = Array(rows.prefix(Self.maxRows))
        }

        var result: [VisualRow] = []
        result.reserveCapacity(rows.count)
        for i in rows.indices {
            let temp = rows[i]
            let rowMinX = floor(temp.minX) - 1
            let rowMaxX = ceil(temp.maxX) + 1
            let ownTopY: CGFloat = (i == 0)
                ? 0
                : (rows[i - 1].maxY + temp.minY) * 0.5
            let ownBottomY: CGFloat = (i == rows.count - 1)
                ? renderHeight
                : (temp.maxY + rows[i + 1].minY) * 0.5
            let sortedSegs = temp.segments.sorted { $0.startTime < $1.startTime }
            let endTime = sortedSegs.last.map { $0.startTime + $0.duration } ?? 0
            let rowWaveAmp = Float(min(1.0, max(0.25, (rowMaxX - rowMinX) / (currentFontSize * 4.5))))

            result.append(VisualRow(
                minY: temp.minY,
                maxY: temp.maxY,
                minX: rowMinX,
                maxX: rowMaxX,
                ownTopY: ownTopY,
                ownBottomY: ownBottomY,
                endTime: endTime,
                rowWaveAmp: rowWaveAmp,
                segments: sortedSegs
            ))
        }
        return result
    }

    // MARK: - Single-Pass Metal Render

    private func renderCurrentFrame(at effectiveTime: TimeInterval) {
        guard let pipeline = metalPipeline,
              let mLayer = metalLayer,
              let sharpTex = sharpMaskTexture,
              let blurTex = blurredMaskTexture,
              currentRenderSize.width > 1,
              currentRenderSize.height > 1,
              !visualRows.isEmpty else {
            return
        }

        guard let drawable = mLayer.nextDrawable(),
              let cmdBuffer = pipeline.commandQueue.makeCommandBuffer() else {
            return
        }

        var uniforms = buildUniforms(at: effectiveTime)

        renderPassDescriptor.colorAttachments[0].texture = drawable.texture

        guard let encoder = cmdBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor) else {
            return
        }

        encoder.setRenderPipelineState(pipeline.pipelineState)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<WaterWaveUniforms>.stride, index: 0)
        encoder.setFragmentTexture(sharpTex, index: 0)
        encoder.setFragmentTexture(blurTex, index: 1)
        encoder.setFragmentSamplerState(pipeline.samplerState, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()

        cmdBuffer.present(drawable)
        cmdBuffer.commit()
    }

    private func buildUniforms(at effectiveTime: TimeInterval) -> WaterWaveUniforms {
        let bandWidth = max(currentFontSize * 2.3, 52.0)
        var uniforms = WaterWaveUniforms()
        uniforms.viewSize = SIMD2<Float>(Float(currentRenderSize.width), Float(currentRenderSize.height))
        uniforms.fontSize = Float(currentFontSize)
        uniforms.waveTime = waveTime
        uniforms.rowCount = Int32(min(visualRows.count, Self.maxRows))
        uniforms.inactiveColor = cachedInactiveVec
        uniforms.trailColor = cachedTrailVec

        withUnsafeMutablePointer(to: &uniforms.rows) { rowsPtr in
            rowsPtr.withMemoryRebound(to: WaterWaveRowUniform.self, capacity: Self.maxRows) { buf in
                for i in 0..<min(visualRows.count, Self.maxRows) {
                    let row = visualRows[i]
                    let sweepX = computeSweepEdgeX(in: row, at: effectiveTime)
                    let fullWidth = row.maxX - row.minX
                    let exitOffset: CGFloat
                    if (sweepX - row.minX) >= fullWidth - 0.5 && effectiveTime > row.endTime {
                        let elapsed = effectiveTime - row.endTime
                        exitOffset = min(bandWidth, CGFloat(elapsed / Self.wavefrontExitDuration) * bandWidth)
                    } else {
                        exitOffset = 0
                    }
                    let hasStarted: Float = (sweepX > row.minX + 0.2) ? 1.0 : 0.0
                    buf[i] = WaterWaveRowUniform(
                        rect: SIMD4<Float>(Float(row.minX), Float(row.maxX), Float(row.minY), Float(row.maxY)),
                        sweep: SIMD4<Float>(Float(sweepX), Float(exitOffset), row.rowWaveAmp, hasStarted),
                        bounds: SIMD4<Float>(Float(row.ownTopY), Float(row.ownBottomY), 0, 0)
                    )
                }
            }
        }
        return uniforms
    }

    private func computeSweepEdgeX(in row: VisualRow, at time: TimeInterval) -> CGFloat {
        guard let first = row.segments.first, let last = row.segments.last else { return row.minX }
        if time <= first.startTime { return row.minX }
        if time >= last.startTime + last.duration { return row.maxX }

        var edgeX = row.minX
        for seg in row.segments {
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
        return min(row.maxX, edgeX)
    }

    // MARK: - Color Helpers

    /// 将主题色提亮并约束饱和度，使全部主题在深色模糊封面上都能呈现饱和通透的已唱拖尾
    private func vividThemeTrailColor(_ color: NSColor) -> NSColor {
        let srgb = color.usingColorSpace(.sRGB) ?? .white
        var hue: CGFloat = 0
        var sat: CGFloat = 0
        var bri: CGFloat = 0
        var alpha: CGFloat = 0
        srgb.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &alpha)
        if sat < 0.14 {
            return NSColor(hue: hue, saturation: sat * 0.5, brightness: 0.94, alpha: 1.0)
        }
        let targetSat = min(max(sat, 0.68), 0.86)
        let targetBri = max(bri, 0.94)
        return NSColor(hue: hue, saturation: targetSat, brightness: targetBri, alpha: 1.0)
    }

    private func colorToVec4(_ color: NSColor) -> SIMD4<Float> {
        let srgb = color.usingColorSpace(.sRGB) ?? .white
        return SIMD4<Float>(
            Float(srgb.redComponent),
            Float(srgb.greenComponent),
            Float(srgb.blueComponent),
            Float(srgb.alphaComponent)
        )
    }

    private func colorsEqual(_ a: NSColor, _ b: NSColor) -> Bool {
        guard let ca = a.usingColorSpace(.sRGB), let cb = b.usingColorSpace(.sRGB) else { return false }
        return abs(ca.redComponent - cb.redComponent) < 0.005
            && abs(ca.greenComponent - cb.greenComponent) < 0.005
            && abs(ca.blueComponent - cb.blueComponent) < 0.005
            && abs(ca.alphaComponent - cb.alphaComponent) < 0.005
    }
}
