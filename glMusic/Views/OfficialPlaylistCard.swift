import SwiftUI

// MARK: - Official Playlist Card (独立 Cell，遵循 Equatable 阻断无用重绘)

struct OfficialPlaylistCard: View, Equatable {
    let playlist: APIPlaylist
    var onSelect: (() -> Void)?
    var onPlay: (() -> Void)?

    @Environment(ThemeManager.self) private var themeManager
    @State private var isHovering = false
    @State private var hoverDebounceTask: Task<Void, Never>?
    @State private var isPlayHovering = false
    @State private var isLoadingTracks = false

    static func == (lhs: OfficialPlaylistCard, rhs: OfficialPlaylistCard) -> Bool {
        lhs.playlist.id == rhs.playlist.id &&
        lhs.playlist.name == rhs.playlist.name &&
        lhs.playlist.displayCover == rhs.playlist.displayCover &&
        lhs.playlist.playCount == rhs.playlist.playCount
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // MARK: - Cover with Overlay
            ZStack(alignment: .bottomTrailing) {
                // 封面点击
                Button {
                    onSelect?()
                } label: {
                    CachedAsyncCoverView(
                        urlString: playlist.displayCover,
                        placeholderIcon: "music.note.list",
                        targetSize: 200,
                        cornerRadius: 10
                    )
                }
                .buttonStyle(.plain)

                // 播放量角标 (左下角)
                if let count = playlist.playCount {
                    VStack {
                        Spacer()
                        HStack {
                            HStack(spacing: 3) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 8))
                                Text(formatCount(count))
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.55))
                            .clipShape(Capsule())

                            Spacer()
                        }
                    }
                    .padding(8)
                    .allowsHitTesting(false)
                }

                // 悬停快捷播放按钮 (右下角)
                Button {
                    loadAndPlay()
                } label: {
                    ZStack {
                        Circle()
                            .fill(themeManager.accentColor)
                            .frame(width: 38, height: 38)
                            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)

                        if isLoadingTracks {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .offset(x: 1.5)
                        }
                    }
                    .scaleEffect(isPlayHovering ? 1.08 : 1.0)
                }
                .buttonStyle(.plain)
                .onHover { isHovered in
                    withAnimation(.easeInOut(duration: 0.1)) {
                        isPlayHovering = isHovered
                    }
                }
                .padding(8)
                .opacity(isHovering ? 1 : 0)
                .allowsHitTesting(isHovering)
            }
            .aspectRatio(1, contentMode: .fit)
            .scaleEffect(isHovering ? 1.02 : 1.0)
            .shadow(
                color: isHovering ? .black.opacity(0.18) : .clear,
                radius: isHovering ? 6 : 0,
                y: isHovering ? 3 : 0
            )
            .animation(.easeInOut(duration: 0.15), value: isHovering)
            .onHover { hovering in
                hoverDebounceTask?.cancel()
                if hovering {
                    // 滑动防抖抑制：当用户连续滚动掠过卡片不足 120ms 时，不触发阴影与放大动画
                    hoverDebounceTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 120_000_000) // 120ms
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeInOut(duration: 0.15)) {
                            isHovering = true
                        }
                    }
                } else {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isHovering = false
                    }
                }
            }

            // MARK: - Title (固定 38pt 高度与顶部对齐，彻底消除单行/双行标题导致的网格高度不一与错位)
            Button {
                onSelect?()
            } label: {
                Text(playlist.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 38, alignment: .topLeading)
            }
            .buttonStyle(.plain)
        }
    }

    private func loadAndPlay() {
        guard !isLoadingTracks else { return }
        isLoadingTracks = true
        onPlay?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            isLoadingTracks = false
        }
    }

    private func formatCount(_ count: Int) -> String {
        if count >= 100_000_000 {
            return String(format: "%.1f亿", Double(count) / 100_000_000)
        } else if count >= 10_000 {
            return String(format: "%.1f万", Double(count) / 10_000)
        } else {
            return "\(count)"
        }
    }
}
