//
//  LyricsStyleSettingsView.swift
//  glMusic
//
//  Created by go love on 11/8/26.
//

import SwiftUI

/// 歌词对齐方式
enum LyricsAlignment: String, CaseIterable, Identifiable {
    case leading = "leading"
    case center = "center"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leading: return "居左".localized
        case .center: return "居中".localized
        }
    }

    var iconName: String {
        switch self {
        case .leading: return "text.alignleft"
        case .center: return "text.aligncenter"
        }
    }

    var textAlignment: TextAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        }
    }

    var horizontalAlignment: HorizontalAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        }
    }

    var frameAlignment: Alignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        }
    }
}

/// 歌词字号档位
enum LyricsFontSize: String, CaseIterable, Identifiable {
    case standard = "standard"
    case large = "large"
    case huge = "huge"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: return "标准".localized
        case .large: return "放大".localized
        case .huge: return "巨幕".localized
        }
    }

    var activeFontSize: CGFloat {
        switch self {
        case .standard: return 24
        case .large: return 30
        case .huge: return 36
        }
    }

    var inactiveFontSize: CGFloat {
        switch self {
        case .standard: return 22
        case .large: return 27
        case .huge: return 32
        }
    }

    var activeTranslationSize: CGFloat {
        switch self {
        case .standard: return 18
        case .large: return 22
        case .huge: return 26
        }
    }

    var inactiveTranslationSize: CGFloat {
        switch self {
        case .standard: return 16
        case .large: return 20
        case .huge: return 23
        }
    }

    var lineSpacing: CGFloat {
        switch self {
        case .standard: return 7
        case .large: return 9
        case .huge: return 12
        }
    }
}

/// 歌词背景风格
enum LyricsBackgroundStyle: String, CaseIterable, Identifiable {
    case dynamicAura = "dynamicAura"
    case staticArtwork = "staticArtwork"
    case appleMusic = "appleMusic"
    case pureDark = "pureDark"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dynamicAura: return "流光氛围".localized
        case .staticArtwork: return "柔焦封面".localized
        case .appleMusic: return "浓郁流光".localized
        case .pureDark: return "深邃纯黑".localized
        }
    }
}

/// 歌词显示样式持久化管理器
@Observable @MainActor
final class LyricsStyleManager {
    static let shared = LyricsStyleManager()

    var alignment: LyricsAlignment {
        didSet { UserDefaults.standard.set(alignment.rawValue, forKey: "lyrics_alignment") }
    }

    var fontSize: LyricsFontSize {
        didSet { UserDefaults.standard.set(fontSize.rawValue, forKey: "lyrics_font_size") }
    }

    var backgroundStyle: LyricsBackgroundStyle {
        didSet { UserDefaults.standard.set(backgroundStyle.rawValue, forKey: "lyrics_background_style") }
    }

    var isDepthBlurEnabled: Bool {
        didSet { UserDefaults.standard.set(isDepthBlurEnabled, forKey: "lyrics_depth_blur") }
    }

    var isTranslationEnabled: Bool {
        didSet { UserDefaults.standard.set(isTranslationEnabled, forKey: "lyrics_show_translation") }
    }

    var isRomanizationEnabled: Bool {
        didSet { UserDefaults.standard.set(isRomanizationEnabled, forKey: "lyrics_show_romanization") }
    }

    var followArtworkAccent: Bool {
        didSet { UserDefaults.standard.set(followArtworkAccent, forKey: "lyrics_follow_artwork_accent") }
    }

    private init() {
        let alignRaw = UserDefaults.standard.string(forKey: "lyrics_alignment") ?? LyricsAlignment.leading.rawValue
        self.alignment = LyricsAlignment(rawValue: alignRaw) ?? .leading

        let sizeRaw = UserDefaults.standard.string(forKey: "lyrics_font_size") ?? LyricsFontSize.standard.rawValue
        self.fontSize = LyricsFontSize(rawValue: sizeRaw) ?? .standard

        let bgRaw = UserDefaults.standard.string(forKey: "lyrics_background_style") ?? LyricsBackgroundStyle.staticArtwork.rawValue
        self.backgroundStyle = LyricsBackgroundStyle(rawValue: bgRaw) ?? .staticArtwork

        self.isDepthBlurEnabled = UserDefaults.standard.object(forKey: "lyrics_depth_blur") as? Bool ?? true
        self.isTranslationEnabled = UserDefaults.standard.object(forKey: "lyrics_show_translation") as? Bool ?? true
        self.isRomanizationEnabled = UserDefaults.standard.object(forKey: "lyrics_show_romanization") as? Bool ?? true
        self.followArtworkAccent = UserDefaults.standard.object(forKey: "lyrics_follow_artwork_accent") as? Bool ?? true
    }
}

/// 放置在 LyricsView 顶栏的歌词样式配置按钮
struct LyricsStyleButton: View {
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    @State private var showPopover = false
    @State private var isHovered = false

    var body: some View {
        Button {
            showPopover.toggle()
        } label: {
            Image(systemName: "textformat.size")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(
                    showPopover ? themeManager.accentColor : (isHovered ? .white : .white.opacity(0.8))
                )
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("歌词显示样式".localized)
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            LyricsStyleSettingsPopover()
                .environment(player)
                .environment(themeManager)
        }
    }
}

