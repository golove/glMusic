import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

/// 轻量 sRGB 值类型：每行仅转换一次 NSColor，保证 Equatable 极速比较
private struct RGBColor: Equatable {
    let r: Double
    let g: Double
    let b: Double

    static let white = RGBColor(r: 1.0, g: 1.0, b: 1.0)

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    init(_ color: Color) {
        #if canImport(AppKit)
        let base = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.white
        self.r = Double(base.redComponent)
        self.g = Double(base.greenComponent)
        self.b = Double(base.blueComponent)
        #else
        self.r = 1.0
        self.g = 1.0
        self.b = 1.0
        #endif
    }

    func blendedWithWhite(_ amount: Double) -> RGBColor {
        let t = min(1.0, max(0.0, amount))
        return RGBColor(
            r: r + (1.0 - r) * t,
            g: g + (1.0 - g) * t,
            b: b + (1.0 - b) * t
        )
    }

    var color: Color {
        Color(red: r, green: g, blue: b)
    }
}

/// 静态固定 stops 的羽化遮罩渐变：CoreAnimation 仅光栅化一次，推进阶段纯靠 GPU scaleEffect 零重绘
private let featheredSweepMask = LinearGradient(
    stops: [
        .init(color: .white, location: 0.0),
        .init(color: .white, location: 0.84),
        .init(color: .clear, location: 1.0)
    ],
    startPoint: .leading,
    endPoint: .trailing
)

/// 行级卡拉OK高亮组件（逐字渲染已统一迁移至 KaraokeLineNSView / DesktopKaraokeNSView）
struct KaraokeLyricLineView: View {

    let text: String
    let isActive: Bool
    let progress: Double
    let font: Font
    let textAlignment: TextAlignment
    var inactiveColor: Color = Color.white.opacity(0.35)
    var customGradient: [Color]?
    /// 主题色（nil 时回退纯白高光，保持既有桌面歌词兼容）
    var accentColor: Color?
    /// 保留参数以兼容既有调用点
    var words: [LyricWord] = []
    var currentTime: TimeInterval = 0
    var wraps: Bool = true

    private var frameAlignment: Alignment {
        switch textAlignment {
        case .center: return .center
        case .trailing: return .trailing
        default: return .leading
        }
    }

    private func makeActiveGradient(accentRGB: RGBColor?) -> LinearGradient {
        if let custom = customGradient, !custom.isEmpty {
            return LinearGradient(colors: custom, startPoint: .top, endPoint: .bottom)
        }
        guard let accentRGB else {
            return LinearGradient(colors: [.white, .white], startPoint: .top, endPoint: .bottom)
        }
        return LinearGradient(
            colors: [.white, accentRGB.blendedWithWhite(0.32).color],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    var body: some View {
        let accentRGB = accentColor.map(RGBColor.init)

        if isActive && progress > 0.0 && progress < 1.0 {
            let activeGradient = makeActiveGradient(accentRGB: accentRGB)
            let safeProgress = min(1.0, max(0.0, progress))
            ZStack(alignment: frameAlignment) {
                Text(text)
                    .font(font)
                    .multilineTextAlignment(textAlignment)
                    .foregroundStyle(inactiveColor)

                Text(text)
                    .font(font)
                    .multilineTextAlignment(textAlignment)
                    .foregroundStyle(activeGradient)
                    .mask(alignment: .leading) {
                        featheredSweepMask
                            .scaleEffect(x: min(1.18, max(0.02, safeProgress * 1.18)), y: 1, anchor: .leading)
                    }
            }
        } else if isActive && progress >= 1.0 {
            Text(text)
                .font(font)
                .multilineTextAlignment(textAlignment)
                .foregroundStyle(makeActiveGradient(accentRGB: accentRGB))
        } else {
            Text(text)
                .font(font)
                .multilineTextAlignment(textAlignment)
                .foregroundStyle(inactiveColor)
        }
    }
}
