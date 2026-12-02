import SwiftUI

// MARK: - Radio Banner Card (焦点电台横幅)

struct RadioBannerCard: View {
    let banner: APIDJBanner
    var onSelect: (() -> Void)?
    @State private var isHovering = false
    @State private var isLoading = false

    var body: some View {
        Button {
            isLoading = true
            onSelect?()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                isLoading = false
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                if let type = banner.typeTitle, !type.isEmpty {
                    Text(type)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.pink)
                        .textCase(.uppercase)
                }

                ZStack(alignment: .bottomTrailing) {
                    CachedAsyncCoverView(
                        urlString: banner.displayPic ?? banner.pic?.httpsURL,
                        placeholderIcon: "dot.radiowaves.left.and.right",
                        targetSize: 380,
                        cornerRadius: 12,
                        cancelOnDisappear: true,
                        fixedSize: true,
                        customHeight: 180
                    )
                    .frame(width: 380, height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    // 悬停操作指示器
                    if isHovering || isLoading {
                        ZStack {
                            Circle()
                                .fill(isLoading ? Color.black.opacity(0.6) : Color.pink)
                                .frame(width: 40, height: 40)
                                .shadow(color: .black.opacity(0.3), radius: 6, y: 3)

                            if isLoading {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(.white)
                            } else {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 16))
                                    .foregroundStyle(.white)
                                    .offset(x: 1)
                            }
                        }
                        .padding(14)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(isHovering ? 0.22 : 0.1), radius: isHovering ? 12 : 8, y: 4)
                .scaleEffect(isHovering ? 1.02 : 1.0)
            }
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .frame(width: 380)
        .onHover { isHovered in withAnimation(.easeInOut(duration: 0.15)) { isHovering = isHovered } }
    }
}

// MARK: - Radio Station Card (电台方形卡片)

struct RadioStationCard: View {
    let radio: APIDJRadio
    var onSelect: (() -> Void)?
    var onQuickPlay: (() -> Void)?

    @State private var isHovering = false
    @State private var isPlayHovering = false
    @State private var isLoadingPlay = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                // 封面
                Button {
                    onSelect?()
                } label: {
                    CachedAsyncCoverView(
                        urlString: radio.displayCover ?? radio.picUrl,
                        placeholderIcon: "dot.radiowaves.left.and.right",
                        targetSize: 170,
                        cornerRadius: 10,
                        cancelOnDisappear: true,
                        fixedSize: true
                    )
                }
                .buttonStyle(.plain)
                .contentShape(RoundedRectangle(cornerRadius: 10))
                .shadow(
                    color: .black.opacity(isHovering ? 0.2 : 0.06),
                    radius: isHovering ? 8 : 2,
                    y: isHovering ? 4 : 1
                )
                .scaleEffect(isHovering ? 1.03 : 1.0)

                // 悬停快捷播放按钮
                if isHovering {
                    Button {
                        isLoadingPlay = true
                        onQuickPlay?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                            isLoadingPlay = false
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(.pink)
                                .frame(width: 36, height: 36)
                                .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                                .scaleEffect(isPlayHovering ? 1.08 : 1.0)

                            if isLoadingPlay {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(.white)
                            } else {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.white)
                                    .offset(x: 1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(10)
                    .onHover { isHovered in isPlayHovering = isHovered }
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .onHover { isHovered in withAnimation(.easeInOut(duration: 0.15)) { isHovering = isHovered } }

            // 标题与副标题
            VStack(alignment: .leading, spacing: 3) {
                Text(radio.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)

                HStack(spacing: 4) {
                    if let cat = radio.category, !cat.isEmpty {
                        Text(cat)
                            .font(.system(size: 11))
                            .foregroundStyle(.pink)
                    }

                    if !radio.displaySubCount.isEmpty {
                        Text("· \(radio.displaySubCount)")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
            }
            .frame(width: 170, alignment: .leading)
        }
    }
}
