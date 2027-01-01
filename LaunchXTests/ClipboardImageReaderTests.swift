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

    // MARK: - 降采样缩略图

    /// 生成指定尺寸的 PNG（面板预览场景：原图远大于缩略图）。
    private func makePNG(width: Int, height: Int) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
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

    func testThumbnailDownsamplesLargeImage() {
        let png = makePNG(width: 1200, height: 800)

        let thumb = ClipboardImageReader.thumbnail(from: png, maxPixelSize: 100)

        XCTAssertNotNil(thumb)
        // NSImage.size 被设为像素尺寸（thumbnail(from:) 内部约定），最长边应 ≤ 100
        let size = thumb!.size
        XCTAssertEqual(max(size.width, size.height), 100, "缩略图最长边应降采样到 maxPixelSize")
        XCTAssertEqual(
            size.width / max(size.height, 1), 1.5, accuracy: 0.05, "应保持原图宽高比")
    }

    func testThumbnailDoesNotUpscaleSmallImage() {
        let png = makePNG(width: 64, height: 48)

        let thumb = ClipboardImageReader.thumbnail(from: png, maxPixelSize: 400)

        XCTAssertNotNil(thumb)
        XCTAssertEqual(thumb!.size.width, 64, "小图不应被放大")
        XCTAssertEqual(thumb!.size.height, 48, "小图不应被放大")
    }

    func testThumbnailRejectsInvalidData() {
        XCTAssertNil(ClipboardImageReader.thumbnail(from: Data("not an image".utf8), maxPixelSize: 100))
        XCTAssertNil(ClipboardImageReader.thumbnail(from: Data(), maxPixelSize: 100))
    }

    func testPixelDimensionsReadsMetadataOnly() {
        let png = makePNG(width: 1200, height: 800)

        let size = ClipboardImageReader.pixelDimensions(from: png)

        XCTAssertEqual(size?.width, 1200)
        XCTAssertEqual(size?.height, 800)
    }

    func testPixelDimensionsRejectsInvalidData() {
        XCTAssertNil(ClipboardImageReader.pixelDimensions(from: Data("nope".utf8)))
        XCTAssertNil(ClipboardImageReader.pixelDimensions(from: Data()))
    }
}
