//
//  LyricsView.swift
//  glMusic
//
//  Created by go love on 10/26/26.
//

import SwiftUI

struct LyricsView: View {
    @Binding var selection: String?

    init(selection: Binding<String?>? = nil) {
        self._selection = selection ?? .constant(nil)
    }

    var body: some View {
        GeometryReader { outer in
        ZStack {
            LyricsBackgroundArtwork()
                .frame(width: outer.size.width, height: outer.size.height)
                .clipped()

            GeometryReader { geometry in
                let availableWidth = geometry.size.width
                let availableHeight = geometry.size.height

                let maxFromHeight = max(240, availableHeight * 0.46 - 20)
                let maxFromWidth = max(240, availableWidth * 0.30)
                let coverSize: CGFloat = min(max(260, min(maxFromHeight, maxFromWidth)), 520)
                let leadingInset: CGFloat = min(max(72, availableWidth * 0.10), 150)
                let trailingInset: CGFloat = min(max(24, availableWidth * 0.032), 48)
                let columnSpacing: CGFloat = min(max(44, availableWidth * 0.045), 76)
                let rightColumnWidth: CGFloat = min(
                    max(480, availableWidth - leadingInset - coverSize - columnSpacing - trailingInset),
                    980
                )

                HStack(alignment: .center, spacing: columnSpacing) {
                    LyricsLeftArtSection(selection: $selection, coverSize: coverSize)
                        .frame(width: coverSize, height: availableHeight, alignment: .center)

                    LyricsScrollAreaView()
                        .frame(width: rightColumnWidth, height: availableHeight)
                }
                .padding(.leading, leadingInset)
                .padding(.trailing, trailingInset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }

            LyricsTopBarView()
                .frame(width: outer.size.width)
                .position(x: outer.size.width / 2, y: 21)
                .zIndex(10)
        }
        .frame(width: outer.size.width, height: outer.size.height)
        }
        .ignoresSafeArea()
    }
}

struct LyricsBackgroundArtwork: View {
    @Environment(PlayerManager.self) private var player

    var body: some View {
        AmbientMeshGradientView(
            artwork: player.currentArtwork,
            songId: player.currentSong?.id ?? 0
        )
    }
}

struct LyricsTopBarView: View {
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    private var desktopLyrics = DesktopLyricsManager.shared
    @State private var isLeftReturnHovered = false
    @State private var isRightControlsHovered = false

    var body: some View {
        HStack(alignment: .center) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    player.isShowingLyrics.toggle()
                }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .bold))
                    .padding(8)
                    .foregroundStyle(themeManager.accentColor)
                    .contentShape(Circle())
            }
            .padding(.horizontal, 6)
            .buttonStyle(.plain)
            .opacity(isLeftReturnHovered ? 1.0 : 0.8)
            .animation(.easeInOut(duration: 0.2), value: isLeftReturnHovered)
            .onHover { isLeftReturnHovered = $0 }
            .keyboardShortcut(.escape, modifiers: [])
            .help("返回 (Esc)".localized)
            .padding(.leading, 74)

            Spacer()

            HStack(spacing: 12) {
                Button {
                    desktopLyrics.toggle()
                } label: {
                    Image(systemName: desktopLyrics.isShowing ? "captions.bubble.fill" : "captions.bubble")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(desktopLyrics.isShowing ? themeManager.accentColor : .white.opacity(0.85))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(desktopLyrics.isShowing ? "隐藏桌面悬浮歌词".localized : "显示桌面悬浮歌词".localized)

                LyricsStyleButton()
                AudioDevicePickerButton(style: .lyrics)
                VolumeControlView(
                    trackHeight: 6,
                    sliderWidth: 96,
                    iconColor: .white.opacity(0.9),
                    activeColor: .white,
                    inactiveColor: .white.opacity(0.25),
                    sliderLeading: true
                )
                .frame(width: 130)
            }
            .contentShape(Rectangle())
            .opacity(isRightControlsHovered ? 1.0 : 0.75)
            .animation(.easeInOut(duration: 0.2), value: isRightControlsHovered)
            .onHover { isRightControlsHovered = $0 }
            .padding(.trailing, 28)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 36)
    }
}
