import AppKit
import XCTest

@testable import LaunchX

@MainActor
final class PinImageManagerTests: XCTestCase {

    private func makePNG() -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 16,
            pixelsHigh: 16,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        return rep.representation(using: .png, properties: [:])!
    }

    func testPinCreatesWindowAndCloseRemovesIt() {
        let manager = PinImageManager.shared
        manager.closeAll()

        manager.pin(imageData: makePNG())

        XCTAssertEqual(manager.pins.count, 1)
        guard let panel = manager.pins.first else {
            XCTFail("贴图窗口未创建")
            return
        }
        XCTAssertTrue(panel.isVisible)
        XCTAssertGreaterThan(panel.frame.width, 0)
        XCTAssertGreaterThan(panel.frame.height, 0)

        panel.close()
        XCTAssertTrue(manager.pins.isEmpty)
    }

    func testMultiplePinsAreCascaded() {
        let manager = PinImageManager.shared
        manager.closeAll()

        let data = makePNG()
        manager.pin(imageData: data)
        manager.pin(imageData: data)

        XCTAssertEqual(manager.pins.count, 2)
        if manager.pins.count == 2 {
            XCTAssertNotEqual(manager.pins[0].frame.origin, manager.pins[1].frame.origin)
        }

        manager.closeAll()
        XCTAssertTrue(manager.pins.isEmpty)
    }

    func testInvalidDataDoesNotCreatePin() {
        let manager = PinImageManager.shared
        manager.closeAll()

        manager.pin(imageData: Data([0x00, 0x01, 0x02]))

        XCTAssertTrue(manager.pins.isEmpty)
    }
}
