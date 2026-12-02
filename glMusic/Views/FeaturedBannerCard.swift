import SwiftUI

// MARK: - Featured Banner Card (Apple Music 顶部焦点横幅卡片)

struct FeaturedBannerCard: View {
    let banner: APIBanner
    var isFocused: Bool = false
    var onSelect: (() -> Void)?
    @Environment(ThemeManager.self) private var themeManager
    @State private var isHovering = false
    @State private var isLoading = false

    var body: some View {
        Button {
            triggerAction()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                if let type = banner.typeTitle, !type.isEmpty {
                    Text(type)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(themeManager.accentColor)
                        .textCase(.uppercase)
                }

                ZStack(alignment: .bottomTrailing) {
                    CachedAsyncCoverView(
                        urlString: banner.imageUrl,
                        placeholderIcon: "photo",
                        targetSize: 380,
                        cornerRadius: 12,
                        cancelOnDisappear: true,
                        fixedSize: true,
                        customHeight: 180
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(themeManager.accentColor, lineWidth: isFocused ? 2.5 : 0)
                    )

                    // 悬停时、获取焦点时或加载时的操作指示器
                    if isHovering || isFocused || isLoading {
                        badgeView
                            .padding(12)
                            .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 12))
                .shadow(
                    color: isFocused ? themeManager.accentColor.opacity(0.4) : .black.opacity(isHovering ? 0.22 : 0.1),
                    radius: isFocused ? 14 : (isHovering ? 12 : 8),
                    y: isFocused ? 2 : 4
                )
                .scaleEffect((isHovering || isFocused) ? 1.02 : 1.0)
            }
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .frame(width: 380)
        .onHover { isHovered in withAnimation(.easeInOut(duration: 0.15)) { isHovering = isHovered } }
    }

    private func triggerAction() {
        if banner.targetType == 1 {
            isLoading = true
            onSelect?()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                isLoading = false
            }
        } else {
            onSelect?()
        }
    }

    @ViewBuilder
    private var badgeView: some View {
        if isLoading {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 36, height: 36)
                    .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
                ProgressView()
                    .controlSize(.small)
            }
        } else if banner.targetType == 1 {
            // 单曲：显示主题色播放图标
            ZStack {
                Circle()
                    .fill(themeManager.accentColor)
                    .frame(width: 36, height: 36)
                    .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                Image(systemName: "play.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .offset(x: 1)
            }
        } else if banner.targetType == 10 {
            // 专辑
            HStack(spacing: 5) {
                Image(systemName: "opticaldisc")
                Text("专辑".localized)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        } else if banner.targetType == 1000 {
            // 歌单
            HStack(spacing: 5) {
                Image(systemName: "music.note.list")
                Text("歌单".localized)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        } else if banner.targetType == 3000 || banner.url?.hasPrefix("http") == true {
            // 网页 / 活动
            HStack(spacing: 5) {
                Image(systemName: "safari")
                Text("活动".localized)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        }
    }
}

