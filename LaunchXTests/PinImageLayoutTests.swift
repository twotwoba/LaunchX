import AppKit
import XCTest

@testable import LaunchX

final class PinImageLayoutTests: XCTestCase {

    // MARK: - 初始适配尺寸

    func testFittedSizeKeepsAspectRatioAndFitsBounds() {
        let size = PinImageLayout.fittedSize(
            imageSize: NSSize(width: 1000, height: 500),
            maxSize: NSSize(width: 400, height: 400)
        )

        XCTAssertEqual(size.width, 400, accuracy: 0.001)
        XCTAssertEqual(size.height, 200, accuracy: 0.001)
    }

    func testFittedSizeDoesNotUpscaleSmallImages() {
        let size = PinImageLayout.fittedSize(
            imageSize: NSSize(width: 100, height: 50),
            maxSize: NSSize(width: 400, height: 400)
        )

        XCTAssertEqual(size.width, 100, accuracy: 0.001)
        XCTAssertEqual(size.height, 50, accuracy: 0.001)
    }

    func testFittedSizeEnforcesMinimumSide() {
        let size = PinImageLayout.fittedSize(
            imageSize: NSSize(width: 10, height: 10),
            maxSize: NSSize(width: 400, height: 400)
        )

        XCTAssertEqual(size.width, PinImageLayout.minSide, accuracy: 0.001)
        XCTAssertEqual(size.height, PinImageLayout.minSide, accuracy: 0.001)
    }

    func testFittedSizePrioritizesScreenBoundsForExtremeAspect() {
        let size = PinImageLayout.fittedSize(
            imageSize: NSSize(width: 10, height: 10_000),
            maxSize: NSSize(width: 400, height: 400)
        )

        XCTAssertEqual(size.height, 400, accuracy: 0.001)
        XCTAssertLessThan(size.width, PinImageLayout.minSide)
    }

    func testFittedSizeHandlesZeroInput() {
        XCTAssertEqual(
            PinImageLayout.fittedSize(imageSize: .zero, maxSize: NSSize(width: 100, height: 100)),
            .zero)
        XCTAssertEqual(
            PinImageLayout.fittedSize(
                imageSize: NSSize(width: 10, height: 10), maxSize: .zero), .zero)
    }

    // MARK: - 缩放尺寸

    func testSizeScalesImage() {
        let size = PinImageLayout.size(
            imageSize: NSSize(width: 200, height: 100), scale: 1.5)

        XCTAssertEqual(size.width, 300, accuracy: 0.001)
        XCTAssertEqual(size.height, 150, accuracy: 0.001)
    }

    // MARK: - 定位

    private let screenFrame = NSRect(x: 0, y: 0, width: 1000, height: 800)

    func testOriginCentersOnPoint() {
        let origin = PinImageLayout.origin(
            centeredAt: NSPoint(x: 500, y: 400),
            size: NSSize(width: 100, height: 100),
            in: screenFrame
        )

        XCTAssertEqual(origin.x, 450, accuracy: 0.001)
        XCTAssertEqual(origin.y, 350, accuracy: 0.001)
    }

    func testOriginClampsToLeftAndBottomEdges() {
        let origin = PinImageLayout.origin(
            centeredAt: NSPoint(x: 0, y: 0),
            size: NSSize(width: 100, height: 100),
            in: screenFrame
        )

        XCTAssertEqual(origin.x, screenFrame.minX, accuracy: 0.001)
        XCTAssertEqual(origin.y, screenFrame.minY, accuracy: 0.001)
    }

    func testOriginClampsToRightAndTopEdges() {
        let origin = PinImageLayout.origin(
            centeredAt: NSPoint(x: 2000, y: 2000),
            size: NSSize(width: 100, height: 100),
            in: screenFrame
        )

        XCTAssertEqual(origin.x, screenFrame.maxX - 100, accuracy: 0.001)
        XCTAssertEqual(origin.y, screenFrame.maxY - 100, accuracy: 0.001)
    }

    func testOriginPinsOversizedImageToMinEdge() {
        let origin = PinImageLayout.origin(
            centeredAt: NSPoint(x: 500, y: 400),
            size: NSSize(width: 2000, height: 2000),
            in: screenFrame
        )

        XCTAssertEqual(origin.x, screenFrame.minX, accuracy: 0.001)
        XCTAssertEqual(origin.y, screenFrame.minY, accuracy: 0.001)
    }

    func testCascadedOriginIsStableForFirstPin() {
        let point = NSPoint(x: 500, y: 400)
        let size = NSSize(width: 100, height: 100)

        XCTAssertEqual(
            PinImageLayout.cascadedOrigin(
                centeredAt: point, size: size, in: screenFrame, index: 0),
            PinImageLayout.origin(centeredAt: point, size: size, in: screenFrame)
        )
    }

    func testCascadedOriginOffsetsLaterPins() {
        let point = NSPoint(x: 500, y: 400)
        let size = NSSize(width: 100, height: 100)

        let origin = PinImageLayout.cascadedOrigin(
            centeredAt: point, size: size, in: screenFrame, index: 2)

        XCTAssertEqual(origin.x, 450 + PinImageLayout.cascadeStep * 2, accuracy: 0.001)
        XCTAssertEqual(origin.y, 350 - PinImageLayout.cascadeStep * 2, accuracy: 0.001)
    }
}
