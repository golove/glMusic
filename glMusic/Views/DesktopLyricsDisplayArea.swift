//
//  DesktopLyricsDisplayArea.swift
//  glMusic
//

import SwiftUI

// MARK: - 独立歌词渲染展示区 (彻底隔离播放进度刷新，保护毛玻璃与窗口背景 0 重绘)

struct DesktopLyricsDisplayArea: View {
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    private var styleManager = LyricsStyleManager.shared
    var manager: DesktopLyricsManager

    private var currentLyric: LyricLine? {
        guard player.lyrics.indices.contains(player.currentLyricIndex) else {
            return nil
        }
        return player.lyrics[player.currentLyricIndex]
    }

    private var nextLyric: LyricLine? {
        let nextIndex = player.currentLyricIndex + 1
        guard player.lyrics.indices.contains(nextIndex) else {
            return nil
        }
        return player.lyrics[nextIndex]
    }

    var body: some View {
        VStack(spacing: 3) {
            if let current = currentLyric {
                // 第一行：当前歌词 (单层渐变染色，100% 避免错位与双层阴影)
                if styleManager.animationMode == .karaoke {
                    DesktopKaraokeLine(
                        line: current,
                        fontSize: manager.fontSize,
                        backgroundStyle: manager.backgroundStyle
                    )
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    Text(current.text)
                        .font(.system(size: manager.fontSize, weight: .heavy))
                        .foregroundStyle(themeManager.accentColor)
                        .shadow(
                            color: manager.backgroundStyle == .light ? .clear : .black.opacity(0.95),
                            radius: 3,
                            x: 0,
                            y: 1
                        )
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .center)
                }

                // 第二行：译文或下一行预告
                if manager.showTranslation, let trans = current.translation, !trans.isEmpty {
                    Text(trans)
                        .font(.system(size: max(12, manager.fontSize * 0.65), weight: .medium))
                        .foregroundStyle(
                            manager.backgroundStyle == .light
                                ? Color.black.opacity(0.85)
                                : Color.white.opacity(0.85)
                        )
                        .lineLimit(1)
                        .shadow(
                            color: manager.backgroundStyle == .light ? .clear : .black.opacity(0.85),
                            radius: 2,
                            x: 0,
                            y: 1
                        )
                } else if let next = nextLyric {
                    Text(next.text)
                        .font(.system(size: max(12, manager.fontSize * 0.65), weight: .medium))
                        .foregroundStyle(
                            manager.backgroundStyle == .light
                                ? Color.black.opacity(0.6)
                                : Color.white.opacity(0.65)
                        )
                        .lineLimit(1)
                        .shadow(
                            color: manager.backgroundStyle == .light ? .clear : .black.opacity(0.85),
                            radius: 2,
                            x: 0,
                            y: 1
                        )
                }
            } else if let song = player.currentSong {
                Text(song.name + " - " + song.displayArtist)
                    .font(.system(size: manager.fontSize, weight: .bold))
                    .foregroundStyle(manager.backgroundStyle == .light ? Color.black : Color.white)
                    .shadow(
                        color: manager.backgroundStyle == .light ? .clear : .black.opacity(0.8),
                        radius: 3,
                        x: 0,
                        y: 1
                    )
                    .lineLimit(1)

                Text("正在准备歌词...".localized)
                    .font(.system(size: max(12, manager.fontSize * 0.65), weight: .medium))
                    .foregroundStyle(
                        manager.backgroundStyle == .light
                            ? Color.black.opacity(0.6)
                            : Color.white.opacity(0.6)
                    )
            } else {
                Text("glMusic")
                    .font(.system(size: manager.fontSize, weight: .bold))
                    .foregroundStyle(themeManager.accentColor)
                    .shadow(
                        color: manager.backgroundStyle == .light ? .clear : .black.opacity(0.8),
                        radius: 3,
                        x: 0,
                        y: 1
                    )

                Text("优雅的原生音乐播放器".localized)
                    .font(.system(size: max(12, manager.fontSize * 0.65), weight: .medium))
                    .foregroundStyle(
                        manager.backgroundStyle == .light
                            ? Color.black.opacity(0.6)
                            : Color.white.opacity(0.6)
                    )
            }
        }
    }
}

// MARK: - 仅单行卡拉OK文字独立监听时间更新 (0 影响父级排版与背景毛玻璃)

private struct DesktopKaraokeLine: View {
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    let line: LyricLine
    let fontSize: CGFloat
    let backgroundStyle: DesktopLyricsBackgroundStyle

    var body: some View {
        let offsetSec = LyricsStyleManager.shared.lyricOffsetMs / 1000.0
        let effectiveTime = max(0, player.currentTime - offsetSec)
        let progress = line.progress(at: effectiveTime)

        let baseColor: Color = backgroundStyle == .light ? Color.black.opacity(0.8) : Color.white.opacity(0.85)

        if progress > 0.0 && progress < 1.0 {
            // 水平平滑硬件裁剪 (0 CoreText 字符串重排，0 材质着色器与软光栅刷新)
            let safeProgress = min(1.0, max(0.0, progress))

            ZStack(alignment: .leading) {
                Text(line.text)
                    .font(.system(size: fontSize, weight: .heavy))
                    .foregroundStyle(baseColor)
                    .shadow(color: backgroundStyle == .light ? .clear : .black.opacity(0.95), radius: 3, x: 0, y: 1)

                Text(line.text)
                    .font(.system(size: fontSize, weight: .heavy))
                    .foregroundStyle(themeManager.accentColor)
                    .shadow(color: backgroundStyle == .light ? .clear : .black.opacity(0.95), radius: 3, x: 0, y: 1)
                    .mask(alignment: .leading) {
                        GeometryReader { geo in
                            Rectangle()
                                .frame(width: max(0, geo.size.width * safeProgress))
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        }
                    }
            }
        } else if progress >= 1.0 {
            // 已唱完 (progress >= 1.0)：全亮主题色静态文本，0 遮罩开销
            Text(line.text)
                .font(.system(size: fontSize, weight: .heavy))
                .foregroundStyle(themeManager.accentColor)
                .shadow(color: backgroundStyle == .light ? .clear : .black.opacity(0.95), radius: 4, x: 0, y: 1)
                .shadow(color: themeManager.accentColor.opacity(0.35), radius: 6, x: 0, y: 0)
        } else {
            // 待播 (progress <= 0)：未激活底色静态文本，0 遮罩开销
            Text(line.text)
                .font(.system(size: fontSize, weight: .heavy))
                .foregroundStyle(baseColor)
                .shadow(color: backgroundStyle == .light ? .clear : .black.opacity(0.95), radius: 3, x: 0, y: 1)
        }
    }
}
