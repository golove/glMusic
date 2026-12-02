import SwiftUI
import AppKit
import QuartzCore

// MARK: - CoreAnimation 硬件加速流光画布 (GPU 纹理合成器驱动，0.0% CPU 占用)

final class FluidAuraNSView: NSView {
    private let orbCount = 5
    private var orbLayers: [CALayer] = []
    private var currentSongId: Int = -1
    private var isPlaying: Bool = true
    private var isFluidMotionEnabled: Bool = true
    private var currentPalette: ArtworkColorPalette?
    private var lastBounds: CGSize = .zero
    private var hasConfiguredLayout: Bool = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupLayers()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupLayers()
    }

    private func setupLayers() {
        wantsLayer = true
        let root = CALayer()
        root.masksToBounds = true
        root.backgroundColor = NSColor(srgbRed: 0.04, green: 0.05, blue: 0.08, alpha: 1.0).cgColor
        self.layer = root

        // 创建 5 个高保真平滑羽化同心光环图层 (硬件纹理 Quad，纯 GPU 硬件直通合成，0 CPU 损耗)
        for _ in 0..<orbCount {
            let orb = CALayer()
            orb.minificationFilter = .linear
            orb.magnificationFilter = .linear
            root.addSublayer(orb)
            orbLayers.append(orb)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        needsLayout = true
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let width = bounds.width
        let height = bounds.height
        guard width > 20 && height > 20 else { return }

        layer?.frame = bounds

        if !hasConfiguredLayout || abs(width - lastBounds.width) > 1 || abs(height - lastBounds.height) > 1 {
            lastBounds = bounds.size
            hasConfiguredLayout = true
            applyLayoutAndAnimations()
        }
    }

    func update(palette: ArtworkColorPalette, songId: Int, isPlaying: Bool, isFluidMotionEnabled: Bool) {
        let songChanged = (songId != currentSongId)
        currentSongId = songId

        if songChanged || currentPalette != palette {
            applyColors(from: palette, animated: songChanged && currentPalette != nil)
        }

        updateAnimationSpeed(isPlaying: isPlaying, isFluidMotionEnabled: isFluidMotionEnabled)
    }

    private func applyLayoutAndAnimations() {
        let width = bounds.width
        let height = bounds.height
        guard width > 20 && height > 20 else { return }

        let orbDiameter = max(width, height) * 0.95
        let shimmerDiameter = max(width, height) * 0.70

        let orbBounds = CGRect(x: 0, y: 0, width: orbDiameter, height: orbDiameter)
        let shimmerBounds = CGRect(x: 0, y: 0, width: shimmerDiameter, height: shimmerDiameter)

        let centers: [CGPoint] = [
            CGPoint(x: width * 0.38, y: height * 0.36),
            CGPoint(x: width * 0.62, y: height * 0.54),
            CGPoint(x: width * 0.48, y: height * 0.50),
            CGPoint(x: width * 0.50, y: height * 0.50),
            CGPoint(x: width * 0.50, y: height * 0.45)
        ]

        let paths: [CGPath] = [
            makeLissajousPath(
                width: width, height: height,
                centerX: 0.38, centerY: 0.36,
                ampX: 0.18, ampY: 0.12,
                freqX: 1.0, freqY: 2.0
            ),
            makeLissajousPath(
                width: width, height: height,
                centerX: 0.62, centerY: 0.54,
                ampX: 0.16, ampY: 0.14,
                freqX: 1.0, freqY: 1.0
            ),
            makeLissajousPath(
                width: width, height: height,
                centerX: 0.48, centerY: 0.50,
                ampX: 0.18, ampY: 0.15,
                freqX: 2.0, freqY: 1.0
            ),
            makeLissajousPath(
                width: width, height: height,
                centerX: 0.50, centerY: 0.50,
                ampX: 0.12, ampY: 0.10,
                freqX: 1.0, freqY: 2.0
            ),
            makeLissajousPath(
                width: width, height: height,
                centerX: 0.50, centerY: 0.45,
                ampX: 0.22, ampY: 0.12,
                freqX: 1.0, freqY: 2.0
            )
        ]

        // 舒缓优雅的慢速周期 (14.0s ~ 24.0s)：呼吸从容、清晰流动且不急促
        let moveDurations: [CFTimeInterval] = [18.5, 21.2, 16.0, 24.0, 15.0]

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for (idx, orb) in orbLayers.enumerated() {
            guard idx < paths.count else { continue }
            orb.bounds = (idx == 4) ? shimmerBounds : orbBounds
            orb.position = centers[idx]
            orb.opacity = (idx == 4) ? 0.35 : 0.75

            orb.removeAllAnimations()

            // 舒缓温润的闭合大轨迹巡游 (纯 GPU 坐标位移，WindowServer 仅做位置偏移，0 重采样与 0% CPU 损耗)
            let posAnim = CAKeyframeAnimation(keyPath: "position")
            posAnim.path = paths[idx]
            posAnim.duration = moveDurations[idx]
            posAnim.repeatCount = .infinity
            posAnim.calculationMode = .paced
            posAnim.isRemovedOnCompletion = false
            orb.add(posAnim, forKey: "fluidPosition")
        }

        CATransaction.commit()

        if let palette = currentPalette {
            applyColors(from: palette, animated: false)
        }

        updateAnimationSpeed(isPlaying: isPlaying, isFluidMotionEnabled: isFluidMotionEnabled)
    }

    private func applyColors(from palette: ArtworkColorPalette, animated: Bool) {
        currentPalette = palette
        guard orbLayers.count >= 5 else { return }

        let colors = palette.colors

        let updates: () -> Void = { [weak self] in
            guard let self = self else { return }
            self.layer?.backgroundColor = palette.baseBackground.cgColor

            for (idx, orb) in self.orbLayers.enumerated() {
                if idx < 4 {
                    let clr = colors[idx]
                    if let img = self.makeRadialAuraImage(color: clr) {
                        orb.contents = img
                    }
                } else {
                    if let img = self.makeShimmerAuraImage(accentColor: palette.accent) {
                        orb.contents = img
                    }
                }
            }
        }

        if animated {
            CATransaction.begin()
            CATransaction.setAnimationDuration(1.2)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
            updates()
            CATransaction.commit()
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            updates()
            CATransaction.commit()
        }
    }

    private func makeRadialAuraImage(color: NSColor, size: CGFloat = 256) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: Int(size),
            height: Int(size),
            bitsPerComponent: 8,
            bytesPerRow: Int(size) * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        let center = CGPoint(x: size / 2, y: size / 2)
        let radius = size / 2

        let colors = [
            color.withAlphaComponent(0.95).cgColor,
            color.withAlphaComponent(0.70).cgColor,
            color.withAlphaComponent(0.35).cgColor,
            color.withAlphaComponent(0.10).cgColor,
            color.withAlphaComponent(0.0).cgColor
        ] as CFArray

        let locations: [CGFloat] = [0.0, 0.35, 0.65, 0.85, 1.0]

        guard let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: colors,
            locations: locations
        ) else { return nil }

        ctx.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: radius,
            options: .drawsAfterEndLocation
        )

        return ctx.makeImage()
    }

    private func makeShimmerAuraImage(accentColor: NSColor, size: CGFloat = 256) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: Int(size),
            height: Int(size),
            bitsPerComponent: 8,
            bytesPerRow: Int(size) * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        let center = CGPoint(x: size / 2, y: size / 2)
        let radius = size / 2

        let shimmerMid = accentColor.blended(withFraction: 0.60, of: .white) ?? NSColor.white

        let colors = [
            NSColor.white.withAlphaComponent(0.65).cgColor,
            shimmerMid.withAlphaComponent(0.40).cgColor,
            shimmerMid.withAlphaComponent(0.18).cgColor,
            shimmerMid.withAlphaComponent(0.04).cgColor,
            NSColor.clear.cgColor
        ] as CFArray

        let locations: [CGFloat] = [0.0, 0.28, 0.55, 0.80, 1.0]

        guard let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: colors,
            locations: locations
        ) else { return nil }

        ctx.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: radius,
            options: .drawsAfterEndLocation
        )

        return ctx.makeImage()
    }

    private func updateAnimationSpeed(isPlaying: Bool, isFluidMotionEnabled: Bool) {
        self.isPlaying = isPlaying
        self.isFluidMotionEnabled = isFluidMotionEnabled
        let shouldAnimate = isPlaying && isFluidMotionEnabled
        guard let rootLayer = self.layer else { return }

        if shouldAnimate {
            if rootLayer.speed == 0.0 {
                let pausedTime = rootLayer.timeOffset
                rootLayer.speed = 1.0
                rootLayer.timeOffset = 0.0
                rootLayer.beginTime = 0.0
                let timeSincePause = rootLayer.convertTime(CACurrentMediaTime(), from: nil) - pausedTime
                rootLayer.beginTime = timeSincePause
            }
        } else {
            if rootLayer.speed != 0.0 {
                let pausedTime = rootLayer.convertTime(CACurrentMediaTime(), from: nil)
                rootLayer.speed = 0.0
                rootLayer.timeOffset = pausedTime
            }
        }
    }

    private func makeLissajousPath(
        width: CGFloat,
        height: CGFloat,
        centerX: CGFloat,
        centerY: CGFloat,
        ampX: CGFloat,
        ampY: CGFloat,
        freqX: CGFloat,
        freqY: CGFloat,
        steps: Int = 48
    ) -> CGPath {
        let path = CGMutablePath()
        for stepIndex in 0...steps {
            let theta = (CGFloat(stepIndex) / CGFloat(steps)) * 2.0 * .pi
            let posX = (centerX + ampX * sin(theta * freqX)) * width
            let posY = (centerY + ampY * cos(theta * freqY)) * height
            if stepIndex == 0 {
                path.move(to: CGPoint(x: posX, y: posY))
            } else {
                path.addLine(to: CGPoint(x: posX, y: posY))
            }
        }
        path.closeSubpath()
        return path
    }
}
