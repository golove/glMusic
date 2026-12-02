import SwiftUI

/// 逐字卡拉OK动效歌词单行组件
struct KaraokeLyricLineView: View {
    @Environment(ThemeManager.self) private var themeManager

    let text: String
    let isActive: Bool
    let progress: Double
    let font: Font
    let textAlignment: TextAlignment
    var inactiveColor: Color
    var customGradient: [Color]?

    init(
        text: String,
        isActive: Bool,
        progress: Double,
        font: Font,
        textAlignment: TextAlignment,
        activeColor: Color? = nil,
        inactiveColor: Color = Color.white.opacity(0.35),
        glowColor: Color? = nil,
        customGradient: [Color]? = nil
    ) {
        self.text = text
        self.isActive = isActive
        self.progress = progress
        self.font = font
        self.textAlignment = textAlignment
        self.inactiveColor = inactiveColor
        self.customGradient = customGradient
    }

    private var activeGradient: LinearGradient {
        if let custom = customGradient, !custom.isEmpty {
            return LinearGradient(
                colors: custom,
                startPoint: .top,
                endPoint: .bottom
            )
        }
        // 顶部高光亮白过渡到淡化约 60% 的柔和主题渐变色彩，纯文字渐变，清澈透亮不刺眼
        return themeManager.lyricSoftGradient
    }

    var body: some View {
        if isActive && progress > 0.0 && progress < 1.0 {
            // 逐字演唱进行中：底层暗色文本 + 顶层主题色硬件裁剪（0 CoreText 字符串排版重构，0 软光栅开销）
            let safeProgress = min(1.0, max(0.0, progress))
            ZStack(alignment: .leading) {
                Text(text)
                    .font(font)
                    .multilineTextAlignment(textAlignment)
                    .foregroundStyle(inactiveColor)

                Text(text)
                    .font(font)
                    .multilineTextAlignment(textAlignment)
                    .foregroundStyle(activeGradient)
                    .mask(alignment: .leading) {
                        GeometryReader { geo in
                            Rectangle()
                                .frame(width: max(0, geo.size.width * safeProgress))
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        }
                    }
            }
        } else if isActive && progress >= 1.0 {
            // 本行已唱完：直接显示全亮主题色静态文本，0 渐变开销
            Text(text)
                .font(font)
                .multilineTextAlignment(textAlignment)
                .foregroundStyle(activeGradient)
        } else {
            // 未开始演唱 (progress <= 0) 或非活跃行：显示静止底色文本，杜绝提前高亮闪烁
            Text(text)
                .font(font)
                .multilineTextAlignment(textAlignment)
                .foregroundStyle(inactiveColor)
        }
    }
}
