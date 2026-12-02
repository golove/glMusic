//
//  LyricsView.swift
//  glMusic
//
//  Created by go love on 10/26/26.
//

import SwiftUI

struct LyricsView: View {
    @Binding var selection: String?
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    @Environment(LanguageManager.self) private var languageManager

    init(selection: Binding<String?>? = nil) {
        self._selection = selection ?? .constant(nil)
    }

    var body: some View {
        ZStack {
            // Blurred Artwork Background (严格贴合窗口大小，防止图片撑大窗口)
            LyricsBackgroundArtwork()

            // Main Content: 居中流体双栏布局 (实时平滑自适应任意窗口拉伸缩放，窗口变大封面相应等比例放大)
            GeometryReader { geometry in
                let availableWidth = geometry.size.width
                let availableHeight = geometry.size.height

                // 封面尺寸自适应：窗口变大时封面相应放大 (平滑在 260pt ~ 520pt 间线性延展，同时兼顾高度与宽度黄金比例)
                let maxFromHeight = max(240, availableHeight * 0.46 - 20)
                let maxFromWidth = max(240, availableWidth * 0.30)
                let coverSize: CGFloat = min(max(260, min(maxFromHeight, maxFromWidth)), 520)

                // 右侧歌词栏宽度：保证适宜的排版阅读舒适度，同时自适应窗口宽度平滑延展 (460 ~ 720pt)
                let rightColumnWidth: CGFloat = min(max(460, availableWidth * 0.38), 720)

                // 左右两栏自适应间距 (平滑连续线性过渡 48 ~ 88pt)
                let columnSpacing: CGFloat = min(max(48, availableWidth * 0.05), 88)

                HStack(alignment: .center, spacing: columnSpacing) {
                    LyricsLeftArtSection(selection: $selection, coverSize: coverSize)
                        .frame(width: coverSize, height: availableHeight, alignment: .center)

                    LyricsScrollAreaView()
                        .frame(width: rightColumnWidth, height: availableHeight)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            // 顶部常驻导航与控制栏 (左侧返回，右侧播放设备与音量调节，纯净无胶囊，且100%可点击)
            LyricsTopBarView()
        }
        .ignoresSafeArea()
    }
}

// MARK: - Isolated Ambient Mesh Gradient Artwork Background (macOS 15 原生流光流动网格)

struct LyricsBackgroundArtwork: View {
    @Environment(PlayerManager.self) private var player

    var body: some View {
        AmbientMeshGradientView(
            artwork: player.currentArtwork ?? player.currentBlurredArtwork,
            songId: player.currentSong?.id ?? 0
        )
    }
}

// MARK: - Isolated Top Bar Section (顶部两端常驻控制栏，状态与悬停完全隔离)

struct LyricsTopBarView: View {
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    @Environment(LanguageManager.self) private var languageManager
    @State private var isLeftReturnHovered = false
    @State private var isRightControlsHovered = false
    @State private var lastVolume: Double = 0.5

    var body: some View {
        HStack(alignment: .center) {
            topPinnedBar
                .padding(.leading, 74)

            Spacer()

            audioDevicePickerAndVolume
                .padding(.trailing, 28)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .padding(.top, 14)
    }

    private var topPinnedBar: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) {
                player.isShowingLyrics.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .bold))
            }
            .padding(8)
            .foregroundStyle(themeManager.accentColor)
            .background(themeManager.tintColor, in: Circle())
            .overlay(Circle().stroke(themeManager.accentColor.opacity(0.3), lineWidth: 1))
            .contentShape(Circle())
        }
        .padding(.horizontal, 6)
        .buttonStyle(.plain)
        .opacity(isLeftReturnHovered ? 1.0 : 0.8)
        .animation(.easeInOut(duration: 0.2), value: isLeftReturnHovered)
        .onHover { isLeftReturnHovered = $0 }
        .keyboardShortcut(.escape, modifiers: [])
        .help("返回 (Esc)".localized)
    }

    private var audioDevicePickerAndVolume: some View {
        @Bindable var boundPlayer = player
        return HStack(spacing: 12) {
            // 歌词显示样式设置 (字号/对齐/景深/翻译)
            LyricsStyleButton()

            // 选择播放设备 (放到音量调整前面)
            AudioDevicePickerButton(style: .lyrics)

            HStack(spacing: 8) {
                ProgressSlider(
                    value: $boundPlayer.volume,
                    trackHeight: 6,
                    activeColor: .white,
                    inactiveColor: .white.opacity(0.25)
                )
                .frame(width: 96)

                Button {
                    if player.volume > 0 {
                        lastVolume = player.volume
                        player.volume = 0
                    } else {
                        player.volume = lastVolume > 0 ? lastVolume : 0.5
                    }
                } label: {
                    Image(systemName: volumeIcon)
                        .font(.system(size: 18))
                        .foregroundStyle(.white.opacity(0.9))
                        .contentTransition(.symbolEffect(.replace.byLayer))
                        .animation(.smooth(duration: 0.2), value: volumeIcon)
                        .frame(width: 22, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(player.volume == 0 ? "取消静音".localized : "静音".localized)
            }
            .frame(width: 130)
        }
        .contentShape(Rectangle())
        .opacity(isRightControlsHovered ? 1.0 : 0.75)
        .animation(.easeInOut(duration: 0.2), value: isRightControlsHovered)
        .onHover { isRightControlsHovered = $0 }
    }

    private var volumeIcon: String {
        if player.volume == 0    { return "speaker.slash.fill" }
        if player.volume < 0.33  { return "speaker.wave.1.fill" }
        if player.volume < 0.66  { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }
}
