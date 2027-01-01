import XCTest
@testable import glMusic

final class AlbumGalleryLayoutTests: XCTestCase {

    func testCenterCardGeometry() {
        XCTAssertEqual(AlbumGalleryLayoutMath.horizontalOffset(for: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.rotationDegrees(for: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.scale(for: 0), 1.0, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.dimmingOpacity(for: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.zIndex(for: 0), 100.0, accuracy: 0.0001)
    }

    func testPerspectiveRotationSignAndSymmetry() {
        let leftAngle = AlbumGalleryLayoutMath.rotationDegrees(for: -1)
        let rightAngle = AlbumGalleryLayoutMath.rotationDegrees(for: 1)

        // Left cards rotate positively (left edge taller/closer), right cards rotate negatively.
        XCTAssertGreaterThan(leftAngle, 0)
        XCTAssertLessThan(rightAngle, 0)

        for d: CGFloat in [0.5, 1.0, 2.0, 3.5, 5.0] {
            XCTAssertEqual(
                AlbumGalleryLayoutMath.rotationDegrees(for: -d),
                -AlbumGalleryLayoutMath.rotationDegrees(for: d),
                accuracy: 0.0001
            )
            XCTAssertEqual(
                AlbumGalleryLayoutMath.horizontalOffset(for: -d),
                -AlbumGalleryLayoutMath.horizontalOffset(for: d),
                accuracy: 0.0001
            )
        }
    }

    func testHorizontalSpacingAndZIndexMonotonicity() {
        let x0 = AlbumGalleryLayoutMath.horizontalOffset(for: 0)
        let x1 = AlbumGalleryLayoutMath.horizontalOffset(for: 1)
        let x2 = AlbumGalleryLayoutMath.horizontalOffset(for: 2)
        let x3 = AlbumGalleryLayoutMath.horizontalOffset(for: 3)
        let x4 = AlbumGalleryLayoutMath.horizontalOffset(for: 4)

        XCTAssertLessThan(x0, x1)
        XCTAssertLessThan(x1, x2)
        XCTAssertLessThan(x2, x3)
        XCTAssertLessThan(x3, x4)

        // First neighbor step is noticeably wider than outer pleated fan steps.
        XCTAssertGreaterThan(x1 - x0, x3 - x2)

        // Strictly decreasing zIndex outward from center.
        for i in 0..<5 {
            let current = CGFloat(i)
            let next = CGFloat(i + 1)
            XCTAssertGreaterThan(
                AlbumGalleryLayoutMath.zIndex(for: current),
                AlbumGalleryLayoutMath.zIndex(for: next)
            )
            XCTAssertGreaterThan(
                AlbumGalleryLayoutMath.zIndex(for: -current),
                AlbumGalleryLayoutMath.zIndex(for: -next)
            )
        }
    }

    func testInitialCenterIndexAndClamping() {
        XCTAssertEqual(AlbumGalleryLayoutMath.initialCenterIndex(count: 0), 0)
        XCTAssertEqual(AlbumGalleryLayoutMath.initialCenterIndex(count: 1), 0)
        XCTAssertEqual(AlbumGalleryLayoutMath.initialCenterIndex(count: 2), 1)
        XCTAssertEqual(AlbumGalleryLayoutMath.initialCenterIndex(count: 12), 6)

        XCTAssertEqual(AlbumGalleryLayoutMath.clampedIndex(5, count: 0), 0)
        XCTAssertEqual(AlbumGalleryLayoutMath.clampedIndex(-3, count: 10), 0)
        XCTAssertEqual(AlbumGalleryLayoutMath.clampedIndex(4, count: 10), 4)
        XCTAssertEqual(AlbumGalleryLayoutMath.clampedIndex(99, count: 10), 9)
    }

    func testVisibilityWindow() {
        XCTAssertTrue(AlbumGalleryLayoutMath.isVisible(relativeOffset: 0))
        XCTAssertTrue(AlbumGalleryLayoutMath.isVisible(relativeOffset: CGFloat(AlbumGalleryLayoutMath.maxVisibleNeighbors)))
        XCTAssertTrue(AlbumGalleryLayoutMath.isVisible(relativeOffset: -CGFloat(AlbumGalleryLayoutMath.maxVisibleNeighbors)))
        let farOffset = CGFloat(AlbumGalleryLayoutMath.maxVisibleNeighbors) + 4
        XCTAssertFalse(AlbumGalleryLayoutMath.isVisible(relativeOffset: farOffset))
        XCTAssertFalse(AlbumGalleryLayoutMath.isVisible(relativeOffset: -farOffset))
    }

    // MARK: - Native Scroll Mapping Tests

    func testScrollContentWidthAndOffsets() {
        let slot = AlbumGalleryLayoutMath.scrollSlotWidth
        XCTAssertEqual(AlbumGalleryLayoutMath.totalContentWidth(containerWidth: 800, itemCount: 0), 800, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.totalContentWidth(containerWidth: 800, itemCount: 1), 800, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.totalContentWidth(containerWidth: 800, itemCount: 12), 800 + 11 * slot, accuracy: 0.0001)

        XCTAssertEqual(AlbumGalleryLayoutMath.scrollOffsetX(for: 0, itemCount: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.scrollOffsetX(for: -3, itemCount: 12), 0, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.scrollOffsetX(for: 4, itemCount: 12), 4 * slot, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.scrollOffsetX(for: 99, itemCount: 12), 11 * slot, accuracy: 0.0001)
    }

    func testSnappedScrollOffsetRoundingAndBounds() {
        let slot = AlbumGalleryLayoutMath.scrollSlotWidth
        XCTAssertEqual(AlbumGalleryLayoutMath.snappedScrollOffsetX(proposedX: 100, itemCount: 1), 0, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.snappedScrollOffsetX(proposedX: -80, itemCount: 6), 0, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.snappedScrollOffsetX(proposedX: slot * 1.4, itemCount: 6), slot, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.snappedScrollOffsetX(proposedX: slot * 1.6, itemCount: 6), slot * 2, accuracy: 0.0001)
        XCTAssertEqual(AlbumGalleryLayoutMath.snappedScrollOffsetX(proposedX: slot * 9.0, itemCount: 6), slot * 5, accuracy: 0.0001)
    }

    func testNearestIndexFromScrollOffset() {
        let slot = AlbumGalleryLayoutMath.scrollSlotWidth
        XCTAssertEqual(AlbumGalleryLayoutMath.nearestIndex(for: -50, itemCount: 6), 0)
        XCTAssertEqual(AlbumGalleryLayoutMath.nearestIndex(for: 0, itemCount: 6), 0)
        XCTAssertEqual(AlbumGalleryLayoutMath.nearestIndex(for: slot * 2.4, itemCount: 6), 2)
        XCTAssertEqual(AlbumGalleryLayoutMath.nearestIndex(for: slot * 2.6, itemCount: 6), 3)
        XCTAssertEqual(AlbumGalleryLayoutMath.nearestIndex(for: slot * 10, itemCount: 6), 5)
    }

    func testNormalizedScrollOffsetCancelsSidebarInset() {
        let slot = AlbumGalleryLayoutMath.scrollSlotWidth
        let itemCount = 12
        let sideMargin = AlbumGalleryLayoutMath.sideMargin(viewportWidth: 900)
        XCTAssertEqual(sideMargin, 380, accuracy: 0.0001)

        for sidebarInset: CGFloat in [0, 220, 320] {
            let leadingInset = sideMargin + sidebarInset
            let startContentOffset = -leadingInset
            let endContentOffset = CGFloat(itemCount - 1) * slot - leadingInset

            let normalizedStart = AlbumGalleryLayoutMath.normalizedScrollOffsetX(
                contentOffsetX: startContentOffset,
                leadingInset: leadingInset
            )
            let normalizedEnd = AlbumGalleryLayoutMath.normalizedScrollOffsetX(
                contentOffsetX: endContentOffset,
                leadingInset: leadingInset
            )

            XCTAssertEqual(normalizedStart, 0, accuracy: 0.0001)
            XCTAssertEqual(normalizedEnd, CGFloat(itemCount - 1) * slot, accuracy: 0.0001)
            XCTAssertEqual(AlbumGalleryLayoutMath.nearestIndex(for: normalizedStart, itemCount: itemCount), 0)
            XCTAssertEqual(AlbumGalleryLayoutMath.nearestIndex(for: normalizedEnd, itemCount: itemCount), itemCount - 1)
        }
    }

    func testProjectedHitWidthShrinksWithRotation() {
        let centerWidth = AlbumGalleryLayoutMath.projectedHitWidth(for: 0)
        let leftWidth = AlbumGalleryLayoutMath.projectedHitWidth(for: -1)
        let rightWidth = AlbumGalleryLayoutMath.projectedHitWidth(for: 1)

        XCTAssertEqual(centerWidth, AlbumGalleryLayoutMath.cardWidth, accuracy: 0.0001)
        XCTAssertLessThan(leftWidth, 160)
        XCTAssertEqual(leftWidth, rightWidth, accuracy: 0.0001)
    }
}
