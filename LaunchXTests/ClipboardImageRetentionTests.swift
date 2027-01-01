import AppKit
import XCTest

@testable import LaunchX

/// 剪贴板图片内存持有回归测试。
///
/// 背景：addItem 曾把图片写盘后仍让条目持有 PNG 数据，长会话下内存线性累积
/// （实测 5 天 ~75 MB）。修复后落盘即释放，展示/粘贴经 imageCache → 磁盘懒加载回读。
/// 用例必须写成 async：同步用例结束时释放 MainActor class 会崩（工程已知问题）。
@MainActor
final class ClipboardImageRetentionTests: XCTestCase {

    // MARK: - 工具

    private func makePNG(width: Int = 8, height: Int = 8) -> Data {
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

    /// 创建注入临时目录的服务实例，避免读写真实的剪贴板历史。
    private func makeService() throws -> (ClipboardService, URL) {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "LaunchXClipboardRetentionTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        return (ClipboardService(storageURL: tmp), tmp)
    }

    private func imagesDir(_ storageURL: URL) -> URL {
        storageURL.appendingPathComponent("images", isDirectory: true)
    }

    private func pngFiles(in dir: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: dir.path))?.sorted() ?? []
    }

    // MARK: - 用例

    func testAddImageDropsInMemoryDataButKeepsDiskAndLazyAccess() async throws {
        let (service, storageURL) = try makeService()
        defer { try? FileManager.default.removeItem(at: storageURL) }

        let png = makePNG()
        let item = ClipboardItem(contentType: .image, imageData: png)
        service.addItem(item)

        XCTAssertEqual(service.items.count, 1)
        let stored = service.items[0]
        XCTAssertNil(stored.imageData, "落盘后条目不应继续持有 PNG 数据")
        XCTAssertEqual(stored.dataSize, Int64(png.count), "dataSize 应保留 PNG 大小")
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: imagesDir(storageURL)
                    .appendingPathComponent("\(stored.id.uuidString).png").path),
            "PNG 应已写盘")
        XCTAssertEqual(
            service.imageData(for: stored), png, "懒加载应能取回原始图片数据")
    }

    func testDuplicateImageDoesNotDuplicateEntryOrFile() async throws {
        let (service, storageURL) = try makeService()
        defer { try? FileManager.default.removeItem(at: storageURL) }

        let png = makePNG()
        service.addItem(ClipboardItem(contentType: .image, imageData: png))
        service.addItem(ClipboardItem(contentType: .image, imageData: png))

        XCTAssertEqual(service.items.count, 1, "相同图片应命中去重，不新增条目")
        XCTAssertEqual(pngFiles(in: imagesDir(storageURL)).count, 1, "磁盘上不应出现第二个 PNG")
        let stored = service.items[0]
        XCTAssertNil(stored.imageData)
        XCTAssertEqual(stored.dataSize, Int64(png.count), "去重重建后 dataSize 应保留原值")
    }

    func testMoveItemToFrontPreservesDataSizeWithoutImageData() async throws {
        let (service, storageURL) = try makeService()
        defer { try? FileManager.default.removeItem(at: storageURL) }

        let png = makePNG()
        let imageItem = ClipboardItem(contentType: .image, imageData: png)
        service.addItem(imageItem)
        service.addItem(ClipboardItem(contentType: .text, textContent: "hello"))
        // addItem 后文本在最前，图片位于第 2 位
        XCTAssertEqual(service.items[0].contentType, .text)

        service.moveItemToFront(service.items[1])

        XCTAssertEqual(service.items[0].contentType, .image, "图片条目应移到最前")
        XCTAssertEqual(service.items[0].dataSize, Int64(png.count), "移位重建后 dataSize 应保留原值")
        XCTAssertNil(service.items[0].imageData, "移位重建不应复活内存中的图片数据")
    }

    func testPixelSizeAndThumbnailCaches() async throws {
        let (service, storageURL) = try makeService()
        defer { try? FileManager.default.removeItem(at: storageURL) }

        let png = makePNG()
        service.addItem(ClipboardItem(contentType: .image, imageData: png))
        let item = service.items[0]

        // 尺寸：makePNG 默认 8×8，元数据读取并缓存
        let size = service.imagePixelSize(for: item)
        XCTAssertEqual(size?.width, 8)
        XCTAssertEqual(size?.height, 8)

        // 缩略图：两次获取应命中缓存（同一实例），且尺寸不超过 maxPixelSize
        let thumb1 = service.thumbnail(for: item, maxPixelSize: 400)
        let thumb2 = service.thumbnail(for: item, maxPixelSize: 400)
        XCTAssertNotNil(thumb1)
        XCTAssertTrue(thumb1 === thumb2, "第二次获取应命中缩略图缓存")
        XCTAssertLessThanOrEqual(max(thumb1!.size.width, thumb1!.size.height), 400)
    }
}
