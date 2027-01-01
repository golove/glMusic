//
//  CollapsingDetailHeader.swift
//  glMusic
//

import SwiftUI

/// 可随滚动平滑收拢的详情页容器（歌单 / 专辑 / 自建歌单 / 艺人 / 电台）
///
/// 采用“恒定高度占位 Spacer + 顶部叠加层收拢”结构，彻底避免修改 `safeAreaInset` 高度
/// 引发的滚动偏移反馈震荡；封面 `targetSize` 全程保持恒定，缩放纯由 GPU 完成。
struct CollapsingDetailScrollView<
    ExpandedInfo: View,
    CompactTrailing: View,
    TableHeader: View,
    Content: View
>: View {
    let onBack: (() -> Void)?
    let coverURL: String?
    let coverPlaceholderIcon: String
    let title: String
    let compactSubtitle: String?
    let expandedCoverSize: CGFloat
    let expandedHeaderHeight: CGFloat
    let collapsedHeaderHeight: CGFloat
    let tableHeaderHeight: CGFloat
    @ViewBuilder let expandedInfo: () -> ExpandedInfo
    @ViewBuilder let compactTrailing: () -> CompactTrailing
    @ViewBuilder let tableHeader: () -> TableHeader
    @ViewBuilder let content: () -> Content

    @State private var collapseProgress: CGFloat = 0

    init(
        onBack: (() -> Void)?,
        coverURL: String?,
        coverPlaceholderIcon: String,
        title: String,
        compactSubtitle: String? = nil,
        expandedCoverSize: CGFloat = 180,
        expandedHeaderHeight: CGFloat = 200,
        collapsedHeaderHeight: CGFloat = 60,
        tableHeaderHeight: CGFloat = 22,
        @ViewBuilder expandedInfo: @escaping () -> ExpandedInfo,
        @ViewBuilder compactTrailing: @escaping () -> CompactTrailing,
        @ViewBuilder tableHeader: @escaping () -> TableHeader,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.onBack = onBack
        self.coverURL = coverURL
        self.coverPlaceholderIcon = coverPlaceholderIcon
        self.title = title
        self.compactSubtitle = compactSubtitle
        self.expandedCoverSize = expandedCoverSize
        self.expandedHeaderHeight = expandedHeaderHeight
        self.collapsedHeaderHeight = collapsedHeaderHeight
        self.tableHeaderHeight = tableHeaderHeight
        self.expandedInfo = expandedInfo
        self.compactTrailing = compactTrailing
        self.tableHeader = tableHeader
        self.content = content
    }

    private var collapseDistance: CGFloat {
        max(1, expandedHeaderHeight - collapsedHeaderHeight)
    }

    var body: some View {
        let p = collapseProgress
        let currentHeaderHeight = expandedHeaderHeight - (expandedHeaderHeight - collapsedHeaderHeight) * p
        let collapsedCoverSize: CGFloat = 42
        let coverSize = expandedCoverSize - (expandedCoverSize - collapsedCoverSize) * p
        let coverCornerRadius = 12 - 4 * p
        let expandedOpacity = max(0, 1 - p * 2.1)
        let compactOpacity = max(0, min(1, (p - 0.48) / 0.42))

        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear
                        .frame(height: expandedHeaderHeight + tableHeaderHeight)
                        .allowsHitTesting(false)

                    content()
                }
            }
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                max(0, geo.contentOffset.y + geo.contentInsets.top)
            } action: { _, offset in
                let raw = min(1, max(0, offset / collapseDistance))
                let next: CGFloat
                if raw <= 0.005 {
                    next = 0
                } else if raw >= 0.995 {
                    next = 1
                } else {
                    next = raw
                }
                if abs(next - collapseProgress) >= 0.006 || (next == 0 && collapseProgress != 0) || (next == 1 && collapseProgress != 1) {
                    collapseProgress = next
                }
            }

            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    if let onBack {
                        DetailBackButton(onBack: onBack)
                            .padding(.top, 10 + 5 * p)
                    }

                    HStack(alignment: .top, spacing: 18 - 6 * p) {
                        CachedAsyncCoverView(
                            urlString: coverURL,
                            placeholderIcon: coverPlaceholderIcon,
                            targetSize: expandedCoverSize,
                            cornerRadius: 0,
                            cancelOnDisappear: true
                        )
                        .frame(width: coverSize, height: coverSize)
                        .clipShape(RoundedRectangle(cornerRadius: coverCornerRadius, style: .continuous))
                        .shadow(color: .black.opacity(0.15 * (1 - p * 0.55)), radius: 6 - 3 * p, y: 3 - 2 * p)
                        .padding(.top, 10 - 1 * p)

                        ZStack(alignment: .topLeading) {
                            expandedInfo()
                                .frame(maxWidth: .infinity, maxHeight: expandedHeaderHeight, alignment: .topLeading)
                                .opacity(expandedOpacity)
                                .allowsHitTesting(p < 0.5)

                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(title)
                                        .font(.system(size: 16, weight: .bold))
                                        .lineLimit(1)

                                    if let compactSubtitle, !compactSubtitle.isEmpty {
                                        Text(compactSubtitle)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer(minLength: 8)

                                compactTrailing()
                            }
                            .frame(height: collapsedHeaderHeight)
                            .opacity(compactOpacity)
                            .allowsHitTesting(p >= 0.5)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.leading, onBack == nil ? 24 : 4)
                    .padding(.trailing, 24)
                }
                .frame(height: currentHeaderHeight, alignment: .top)
                .clipped()

                tableHeader()
            }
            .background(.ultraThinMaterial)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.primary.opacity(0.08 * p))
                    .frame(height: 0.5)
            }
            .zIndex(2)
        }
        .padding(.top, 6)
    }
}
