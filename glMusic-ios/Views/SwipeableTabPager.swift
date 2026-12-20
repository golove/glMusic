//
//  SwipeableTabPager.swift
//  glMusic-ios
//

import SwiftUI
import UIKit

/// High-frame-rate horizontal paging container for fixed small tab sets (2–6 pages).
///
/// Key differences from `LazyHStack` + `.scrollPosition(id:)` with bidirectional `@State`:
/// - Uses `HStack` so offscreen pages are not torn down and re-measured during programmatic jumps.
/// - Uses a single `ScrollPosition` gated by `isProgrammaticScroll` + `onScrollPhaseChange`,
///   preventing intermediate page IDs from bouncing `selection` back and fighting the animation.
/// - Invokes `onSettled` only after the scroll finishes so heavy view activation / preloading
///   never stalls the tap animation frame.
struct SwipeableTabPager<PageContent: View>: View {
    let pageCount: Int
    @Binding var selection: Int
    let pageWidth: CGFloat
    let pageHeight: CGFloat
    var onSettled: ((Int) -> Void)? = nil
    @ViewBuilder let pageContent: (Int) -> PageContent

    @State private var scrollPosition: ScrollPosition
    @State private var isProgrammaticScroll = false
    @State private var programmaticResetTask: Task<Void, Never>?

    init(
        pageCount: Int,
        selection: Binding<Int>,
        pageWidth: CGFloat,
        pageHeight: CGFloat,
        onSettled: ((Int) -> Void)? = nil,
        @ViewBuilder pageContent: @escaping (Int) -> PageContent
    ) {
        self.pageCount = pageCount
        self._selection = selection
        self.pageWidth = pageWidth
        self.pageHeight = pageHeight
        self.onSettled = onSettled
        self.pageContent = pageContent
        self._scrollPosition = State(initialValue: ScrollPosition(id: selection.wrappedValue))
    }

    var body: some View {
        let safeWidth = max(1, pageWidth)
        let safeHeight = max(1, pageHeight)

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(0..<pageCount, id: \.self) { index in
                    pageContent(index)
                        .frame(width: safeWidth, height: safeHeight)
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition($scrollPosition)
        .frame(width: safeWidth, height: safeHeight)
        .onAppear {
            if scrollPosition.viewID(type: Int.self) != selection {
                scrollPosition.scrollTo(id: selection)
            }
        }
        .onChange(of: pageWidth) { _, newWidth in
            guard newWidth > 0 else { return }
            scrollPosition.scrollTo(id: selection)
        }
        .onChange(of: selection) { _, newValue in
            guard scrollPosition.viewID(type: Int.self) != newValue else {
                onSettled?(newValue)
                return
            }
            isProgrammaticScroll = true
            programmaticResetTask?.cancel()
            withAnimation(.easeInOut(duration: 0.26)) {
                scrollPosition.scrollTo(id: newValue)
            }
            // Fallback in case the scroll finishes without firing a phase change.
            programmaticResetTask = Task {
                try? await Task.sleep(for: .milliseconds(340))
                guard !Task.isCancelled else { return }
                if isProgrammaticScroll {
                    isProgrammaticScroll = false
                    onSettled?(selection)
                }
            }
        }
        .onChange(of: scrollPosition.viewID(type: Int.self)) { _, newID in
            guard !isProgrammaticScroll, let newID, selection != newID else { return }
            selection = newID
        }
        .onScrollPhaseChange { _, newPhase in
            switch newPhase {
            case .interacting:
                programmaticResetTask?.cancel()
                isProgrammaticScroll = false
            case .idle:
                programmaticResetTask?.cancel()
                if isProgrammaticScroll {
                    isProgrammaticScroll = false
                    onSettled?(selection)
                } else if let settledID = scrollPosition.viewID(type: Int.self) {
                    if selection != settledID {
                        selection = settledID
                    }
                    onSettled?(settledID)
                }
            default:
                break
            }
        }
        .onDisappear {
            programmaticResetTask?.cancel()
        }
    }
}

// MARK: - Directional Horizontal Swipe Switcher (Supports Nested Pagers)

/// Enables left/right swipe switching on sub-tabs (such as segmented controls inside
/// scrollable views or nested inside an outer horizontal pager).
///
/// When already at the first/last sub-tab, swipes past the boundary immediately fail in
/// `gestureRecognizerShouldBegin`, handing the gesture cleanly to any outer horizontal pager
/// (e.g. `DiscoverMusicView`) without bounce-trapping.
struct HorizontalSwipeSwitchModifier: ViewModifier {
    let canSwipePrevious: Bool
    let canSwipeNext: Bool
    var preserveLeadingEdgeBackSwipe: Bool = false
    let onSwipePrevious: () -> Void
    let onSwipeNext: () -> Void

    @State private var dragOffset: CGFloat = 0
    @State private var transitionOffset: CGFloat = 0
    @State private var hapticTrigger = 0

    func body(content: Content) -> some View {
        content
            .offset(x: dragOffset + transitionOffset)
            .gesture(
                HorizontalDirectionalPanGesture(
                    canSwipePrevious: canSwipePrevious,
                    canSwipeNext: canSwipeNext,
                    preserveLeadingEdgeBackSwipe: preserveLeadingEdgeBackSwipe,
                    onChanged: { translationX in
                        let damped = translationX * 0.42
                        dragOffset = max(-110, min(110, damped))
                    },
                    onEnded: { translationX, velocityX in
                        let shouldGoNext = canSwipeNext && (translationX < -52 || velocityX < -420)
                        let shouldGoPrevious = canSwipePrevious && (translationX > 52 || velocityX > 420)

                        if shouldGoNext {
                            hapticTrigger += 1
                            dragOffset = 0
                            transitionOffset = 34
                            onSwipeNext()
                            withAnimation(.snappy(duration: 0.24, extraBounce: 0)) {
                                transitionOffset = 0
                            }
                        } else if shouldGoPrevious {
                            hapticTrigger += 1
                            dragOffset = 0
                            transitionOffset = -34
                            onSwipePrevious()
                            withAnimation(.snappy(duration: 0.24, extraBounce: 0)) {
                                transitionOffset = 0
                            }
                        } else {
                            withAnimation(.snappy(duration: 0.22, extraBounce: 0)) {
                                dragOffset = 0
                            }
                        }
                    },
                    onCancelled: {
                        withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                            dragOffset = 0
                        }
                    }
                )
            )
            .sensoryFeedback(.selection, trigger: hapticTrigger)
    }
}

private struct HorizontalDirectionalPanGesture: UIGestureRecognizerRepresentable {
    let canSwipePrevious: Bool
    let canSwipeNext: Bool
    let preserveLeadingEdgeBackSwipe: Bool
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat, CGFloat) -> Void
    let onCancelled: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator(
            canSwipePrevious: canSwipePrevious,
            canSwipeNext: canSwipeNext,
            preserveLeadingEdgeBackSwipe: preserveLeadingEdgeBackSwipe
        )
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.delegate = context.coordinator
        recognizer.maximumNumberOfTouches = 1
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.canSwipePrevious = canSwipePrevious
        context.coordinator.canSwipeNext = canSwipeNext
        context.coordinator.preserveLeadingEdgeBackSwipe = preserveLeadingEdgeBackSwipe
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard let view = recognizer.view else { return }
        let translation = recognizer.translation(in: view)
        let velocity = recognizer.velocity(in: view)
        switch recognizer.state {
        case .began, .changed:
            onChanged(translation.x)
        case .ended:
            onEnded(translation.x, velocity.x)
        case .cancelled, .failed:
            onCancelled()
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var canSwipePrevious: Bool
        var canSwipeNext: Bool
        var preserveLeadingEdgeBackSwipe: Bool

        init(canSwipePrevious: Bool, canSwipeNext: Bool, preserveLeadingEdgeBackSwipe: Bool) {
            self.canSwipePrevious = canSwipePrevious
            self.canSwipeNext = canSwipeNext
            self.preserveLeadingEdgeBackSwipe = preserveLeadingEdgeBackSwipe
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer,
                  let view = pan.view else {
                return false
            }

            if preserveLeadingEdgeBackSwipe && pan.location(in: view).x < 28 {
                return false
            }

            let velocity = pan.velocity(in: view)
            guard abs(velocity.x) > abs(velocity.y) * 1.25 else {
                return false
            }

            if velocity.x < 0 {
                return canSwipeNext
            } else if velocity.x > 0 {
                return canSwipePrevious
            }
            return false
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            if otherGestureRecognizer is UIScreenEdgePanGestureRecognizer {
                return false
            }
            guard let myView = gestureRecognizer.view,
                  let otherScrollView = otherGestureRecognizer.view as? UIScrollView,
                  otherScrollView !== myView,
                  myView.isDescendant(of: otherScrollView),
                  otherGestureRecognizer is UIPanGestureRecognizer,
                  otherScrollView.contentSize.width > otherScrollView.bounds.width + 1 else {
                return false
            }
            return true
        }
    }
}

extension View {
    func horizontalSwipeSwitch(
        canSwipePrevious: Bool,
        canSwipeNext: Bool,
        preserveLeadingEdgeBackSwipe: Bool = false,
        onSwipePrevious: @escaping () -> Void,
        onSwipeNext: @escaping () -> Void
    ) -> some View {
        modifier(
            HorizontalSwipeSwitchModifier(
                canSwipePrevious: canSwipePrevious,
                canSwipeNext: canSwipeNext,
                preserveLeadingEdgeBackSwipe: preserveLeadingEdgeBackSwipe,
                onSwipePrevious: onSwipePrevious,
                onSwipeNext: onSwipeNext
            )
        )
    }
}
