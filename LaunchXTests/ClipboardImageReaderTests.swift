import AppKit
import XCTest

@testable import LaunchX

final class ClipboardImageReaderTests: XCTestCase {

    // MARK: - 工具

    private func makeBitmap(width: Int = 8, height: Int = 8, alpha: Bool = true)
        -> NSBitmapImageRep
    {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: alpha ? 4 : 3,
            hasAlpha: alpha,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        XCTAssertNotNil(rep)
        return rep!
    }

    private func makePNG() -> Data {
        makeBitmap().representation(using: .png, properties: [:])!
    }

    private func makeTIFF() -> Data {
        makeBitmap().tiffRepresentation!
    }

    private func makeJPEG() -> Data {
        makeBitmap(alpha: false).representation(
            using: .jpeg, properties: [.compressionFactor: 0.8])!
    }

    private func makePasteboard() -> NSPasteboard {
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
        return pasteboard
    }

    // MARK: - 剪贴板

    func testReadsPNGData() {
        let pasteboard = makePasteboard()
        let png = makePNG()
        XCTAssertTrue(pasteboard.setData(png, forType: .png))

        let result = ClipboardImageReader.pngData(from: pasteboard)

        XCTAssertEqual(result, png)
    }

    func testReadsTIFFAndConvertsToPNG() {
        let pasteboard = makePasteboard()
        XCTAssertTrue(pasteboard.setData(makeTIFF(), forType: .tiff))

        let result = ClipboardImageReader.pngData(from: pasteboard)

        XCTAssertNotNil(result)
        XCTAssertTrue(ClipboardImageReader.isPNG(result!))
    }

    func testReadsJPEGAndConvertsToPNG() {
        let pasteboard = makePasteboard()
        XCTAssertTrue(
            pasteboard.setData(
                makeJPEG(), forType: NSPasteboard.PasteboardType("public.jpeg")))

        let result = ClipboardImageReader.pngData(from: pasteboard)

        XCTAssertNotNil(result)
        XCTAssertTrue(ClipboardImageReader.isPNG(result!))
    }

    func testEmptyPasteboardReturnsNil() {
        XCTAssertNil(ClipboardImageReader.pngData(from: makePasteboard()))
    }

    func testTextOnlyPasteboardReturnsNil() {
        let pasteboard = makePasteboard()
        XCTAssertTrue(pasteboard.setString("hello", forType: .string))

        XCTAssertNil(ClipboardImageReader.pngData(from: pasteboard))
    }

    // MARK: - 图片文件

    func testReadsImageFile() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileURL = directory.appendingPathComponent("sample.png")
        try makePNG().write(to: fileURL)

        let result = ClipboardImageReader.pngData(fromImageFile: fileURL)

        XCTAssertNotNil(result)
        XCTAssertTrue(ClipboardImageReader.isPNG(result!))
    }

    func testRejectsNonImageFileExtension() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileURL = directory.appendingPathComponent("note.txt")
        try Data("hello".utf8).write(to: fileURL)

        XCTAssertNil(ClipboardImageReader.pngData(fromImageFile: fileURL))
    }
}
