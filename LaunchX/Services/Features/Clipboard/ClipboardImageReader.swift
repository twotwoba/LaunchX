import AppKit
import ImageIO

/// 从剪贴板或图片文件读取图片，并统一转换为 PNG 数据。
/// 剪贴板监控与「贴图」共用这一套格式探测规则，避免两处逻辑漂移。
enum ClipboardImageReader {

    /// 视为图片的本地文件扩展名（Finder 里复制图片文件时的场景）。
    static let imageFileExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "bmp", "tiff", "tif", "heic", "webp",
    ]

    private static let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    /// 按 png → tiff → jpeg → heic → NSImage → 类型名兜底的顺序读取，返回 PNG 数据。
    static func pngData(from pasteboard: NSPasteboard) -> Data? {
        if let data = pasteboard.data(forType: .png) {
            print("[ClipboardImageReader] Found PNG data")
            return data
        }

        let knownTypes: [NSPasteboard.PasteboardType] = [
            .tiff,
            NSPasteboard.PasteboardType("public.jpeg"),
            NSPasteboard.PasteboardType("public.heic"),
        ]
        for type in knownTypes {
            if let data = pasteboard.data(forType: type),
                let pngData = pngData(fromImageData: data)
            {
                print("[ClipboardImageReader] Found image data for type: \(type.rawValue)")
                return pngData
            }
        }

        if let images = pasteboard.readObjects(forClasses: [NSImage.self], options: nil)
            as? [NSImage],
            let image = images.first,
            let pngData = pngData(from: image)
        {
            print("[ClipboardImageReader] Found image via NSImage class")
            return pngData
        }

        for type in pasteboard.types ?? [] {
            let typeString = type.rawValue.lowercased()
            guard
                typeString.contains("image") || typeString.contains("png")
                    || typeString.contains("tiff") || typeString.contains("jpeg")
                    || typeString.contains("jpg") || typeString.contains("heic")
            else { continue }

            if let data = pasteboard.data(forType: type),
                let pngData = pngData(fromImageData: data)
            {
                print("[ClipboardImageReader] Found image data for type: \(type.rawValue)")
                return pngData
            }
        }

        return nil
    }

    /// 读取本地图片文件（扩展名需在白名单内），统一转成 PNG。
    static func pngData(fromImageFile url: URL) -> Data? {
        guard imageFileExtensions.contains(url.pathExtension.lowercased()),
            let data = try? Data(contentsOf: url),
            let image = NSImage(data: data)
        else { return nil }
        return pngData(from: image)
    }

    /// NSImage → PNG；无位图表示时返回 nil。
    static func pngData(from image: NSImage) -> Data? {
        guard let tiffData = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiffData)
        else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    /// 解码降采样缩略图：按 maxPixelSize（最长边像素）直接生成小图。
    /// 面板预览只需 ≤200×85pt，若用 NSImage(data:) 建全尺寸图，渲染缩略图时
    /// ImageIO 仍会解码整张原图（2560×2560 约 26 MB）并驻留在 NSImage 缓存里，
    /// 单元格复用池不销毁就一直占着。CGImageSource 缩略图在解码阶段就降采样，
    /// 位图体积从每张数十 MB 降到 ~0.6 MB（WWDC 推荐的 downsample 模式）。解码失败返回 nil。
    static func thumbnail(from data: Data, maxPixelSize: CGFloat) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    /// 读取图片像素尺寸：仅解析元数据头，不解码位图，开销极小。
    /// 面板 heightOfRow 用它取宽高比—— reloadData 会对全部历史行调用 heightOfRow，
    /// 若在那里读盘解码（曾达 2-5 秒）主线程卡死会触发看门狗强停键盘事件 tap，
    /// 导致注入的修饰键卡死、全局按键错乱。失败返回 nil。
    static func pixelDimensions(from data: Data) -> NSSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = props[kCGImagePropertyPixelWidth] as? CGFloat,
            let height = props[kCGImagePropertyPixelHeight] as? CGFloat
        else { return nil }
        return NSSize(width: width, height: height)
    }

    /// 任意图片数据 → PNG；本身就是 PNG 时原样返回。
    static func pngData(fromImageData data: Data) -> Data? {
        if isPNG(data) { return data }
        guard let image = NSImage(data: data) else { return nil }
        return pngData(from: image)
    }

    static func isPNG(_ data: Data) -> Bool {
        data.starts(with: pngSignature)
    }
}
