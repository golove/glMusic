//
//  HorizontalCarouselContainer.swift
//  glMusic
//

import SwiftUI

/// 非响应式滚动几何存储，避免横向滚动期间每帧触发 @State 重绘导致卡顿
private final class ScrollGeometryBox {
    var offsetX: CGFloat = 0
    var contentWidth: CGFloat = 0
    var containerWidth: CGFloat = 0
}

/// 仿 Apple Music 的横向滚动容器：两端带半透明胶囊左/右翻页箭头，仅在悬停且对应方向可滚动时显示
struct HorizontalCarouselContainer<Content: View>: View {
    var stepFraction: CGFloat = 0.78
    var arrowVerticalOffset: CGFloat = 0
    @ViewBuilder let content: () -> Content

    @State private var scrollPosition = ScrollPosition(x: 0)
    @State private var geometry = ScrollGeometryBox()
    @State private var canScrollLeft = false
    @State private var canScrollRight = false
    @State private var isHovering = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            content()
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: Bool.self) { geo in
            geometry.offsetX = geo.contentOffset.x
            geometry.contentWidth = geo.contentSize.width
            geometry.containerWidth = geo.containerSize.width
            return geo.contentOffset.x > 4
        } action: { _, new in
            if canScrollLeft != new { canScrollLeft = new }
        }
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentSize.width - geo.containerSize.width - geo.contentOffset.x > 4
        } action: { _, new in
            if canScrollRight != new { canScrollRight = new }
        }
        .overlay(alignment: .leading) {
            if canScrollLeft {
                arrowButton(systemName: "chevron.compact.left") {
                    let target = max(0, geometry.offsetX - geometry.containerWidth * stepFraction)
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollPosition.scrollTo(x: target)
                    }
                }
                .padding(.leading, 8)
                .offset(y: arrowVerticalOffset)
                .opacity(isHovering ? 1 : 0)
                .allowsHitTesting(isHovering)
            }
        }
        .overlay(alignment: .trailing) {
            if canScrollRight {
                arrowButton(systemName: "chevron.compact.right") {
                    let maxOffset = max(0, geometry.contentWidth - geometry.containerWidth)
                    let target = min(maxOffset, geometry.offsetX + geometry.containerWidth * stepFraction)
                    withAnimation(.easeInOut(duration: 0.3)) {
                        scrollPosition.scrollTo(x: target)
                    }
                }
                .padding(.trailing, 8)
                .offset(y: arrowVerticalOffset)
                .opacity(isHovering ? 1 : 0)
                .allowsHitTesting(isHovering)
            }
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
    }

    private func arrowButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 54)
                .background(Color.black.opacity(0.5), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 0.6))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusable(false)
    }
}
