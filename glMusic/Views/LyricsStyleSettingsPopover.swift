import SwiftUI

/// 歌词显示样式配置弹窗
struct LyricsStyleSettingsPopover: View {
    @Environment(PlayerManager.self) private var player
    @Environment(ThemeManager.self) private var themeManager
    private var styleManager = LyricsStyleManager.shared

    var body: some View {
        @Bindable var mgr = styleManager

        VStack(alignment: .leading, spacing: 12) {
            // 头部
            HStack(spacing: 8) {
                Image(systemName: "textformat.size")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(themeManager.accentColor)

                Text("歌词显示样式".localized)
                    .font(.headline)

                Spacer()
            }

            Divider()

            // 1. 对齐方式
            VStack(alignment: .leading, spacing: 6) {
                Text("文本对齐".localized)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker("文本对齐".localized, selection: $mgr.alignment) {
                    ForEach(LyricsAlignment.allCases) { item in
                        Label(item.title, systemImage: item.iconName)
                            .tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: .infinity)
            }

            // 2. 字号规格
            VStack(alignment: .leading, spacing: 6) {
                Text("字号大小".localized)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker("字号大小".localized, selection: $mgr.fontSize) {
                    ForEach(LyricsFontSize.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: .infinity)
            }

            // 3. 背景风格
            VStack(alignment: .leading, spacing: 6) {
                Text("背景风格".localized)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker("背景风格".localized, selection: $mgr.backgroundStyle) {
                    ForEach(LyricsBackgroundStyle.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: .infinity)
            }

            Divider()

            // 4. 细节动效与开关
            VStack(alignment: .leading, spacing: 10) {
                settingToggleRow(
                    title: "歌词高亮跟随封面".localized,
                    subtitle: "关闭后使用 App 主题色".localized,
                    isOn: $mgr.followArtworkAccent
                )

                settingToggleRow(
                    title: "景深虚焦效果".localized,
                    subtitle: "非当前行随距离自然失焦虚化".localized,
                    isOn: $mgr.isDepthBlurEnabled
                )

                settingToggleRow(
                    title: "显示外语翻译".localized,
                    subtitle: "双语对照显示".localized,
                    isOn: $mgr.isTranslationEnabled
                )

                settingToggleRow(
                    title: "显示罗马音/音译".localized,
                    subtitle: "在原歌词下方展示读音辅助".localized,
                    isOn: $mgr.isRomanizationEnabled
                )
            }

            Divider()

            // 5. 歌词匹配与时间轴微调
            VStack(alignment: .leading, spacing: 10) {
                Text("歌词匹配与同步".localized)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(player.currentLyricSource.isWordSynced ? themeManager.accentColor : Color.secondary.opacity(0.6))
                            .frame(width: 6, height: 6)
                        Text(player.currentLyricSource.displayName)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(player.currentLyricSource.isWordSynced ? themeManager.accentColor : .secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        (player.currentLyricSource.isWordSynced ? themeManager.accentColor : Color.secondary)
                            .opacity(0.12),
                        in: Capsule()
                    )

                    Spacer(minLength: 4)

                    Button {
                        Task { await player.rematchCurrentLyrics() }
                    } label: {
                        HStack(spacing: 4) {
                            if player.isLoadingLyrics {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            Text("重新匹配".localized)
                                .font(.system(size: 11, weight: .medium))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(player.currentSong == nil || player.isLoadingLyrics)
                }

                HStack(spacing: 8) {
                    Text("时间偏移".localized)
                        .font(.system(size: 12))
                        .foregroundStyle(.primary)

                    Spacer()

                    Button {
                        player.adjustLyricOffset(by: -0.5)
                    } label: {
                        Text("-0.5s")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(player.currentSong == nil)

                    Button {
                        if abs(player.lyricTimeOffset) >= 0.05 {
                            player.resetLyricOffset()
                        }
                    } label: {
                        Text(formattedOffset(player.lyricTimeOffset))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(abs(player.lyricTimeOffset) >= 0.05 ? themeManager.accentColor : .secondary)
                            .frame(minWidth: 44)
                    }
                    .buttonStyle(.plain)
                    .help("点击重置时间偏移".localized)

                    Button {
                        player.adjustLyricOffset(by: 0.5)
                    } label: {
                        Text("+0.5s")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(player.currentSong == nil)
                }
            }
        }
        .padding(16)
        .frame(width: 336)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func settingToggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func formattedOffset(_ offset: TimeInterval) -> String {
        if abs(offset) < 0.05 { return "0.0s" }
        return String(format: "%+.1fs", offset)
    }
}
