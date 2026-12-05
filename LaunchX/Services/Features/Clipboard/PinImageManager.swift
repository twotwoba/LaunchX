import Cocoa
import UniformTypeIdentifiers

/// 管理所有「贴图」浮窗：创建、定位、缩放与关闭。
final class PinImageManager: NSObject, PinImagePanelDelegate {

    static let shared = PinImageManager()

    private(set) var pins: [PinImagePanel] = []

    /// 连续贴图时的错位序号。
    private var cascadeIndex = 0

    private override init() {
        super.init()
    }

    // MARK: - 入口

    /// 贴一张剪贴板历史里的图片。
    func pin(_ item: ClipboardItem) {
        guard item.contentType == .image,
            let data = ClipboardService.shared.imageData(for: item)
        else {
            NSSound.beep()
            return
        }
        pin(imageData: data)
    }

    /// 贴当前系统剪贴板里的图片；支持原始图片数据与 Finder 复制的图片文件。
    func pinFromGeneralPasteboard() {
        let pasteboard = NSPasteboard.general

        if let data = ClipboardImageReader.pngData(from: pasteboard) {
            pin(imageData: data)
            return
        }

        if let urls = pasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        {
            for url in urls
            where ClipboardImageReader.imageFileExtensions.contains(
                url.pathExtension.lowercased())
            {
                if let data = ClipboardImageReader.pngData(fromImageFile: url) {
                    pin(imageData: data)
                    return
                }
            }
        }

        NSSound.beep()
    }

    /// 贴图片数据（统一转为 PNG 存储）；解码失败或尺寸异常时 beep 提示。
    func pin(imageData: Data) {
        guard let pngData = ClipboardImageReader.pngData(fromImageData: imageData),
            let image = NSImage(data: pngData),
            image.size.width > 0, image.size.height > 0
        else {
            NSSound.beep()
            return
        }

        guard let screen = screenUnderMouse() else { return }
        let visibleFrame = screen.visibleFrame
        let maxSize = NSSize(
            width: visibleFrame.width * PinImageLayout.maxScreenRatio,
            height: visibleFrame.height * PinImageLayout.maxScreenRatio
        )
        let initialSize = PinImageLayout.fittedSize(imageSize: image.size, maxSize: maxSize)
        guard initialSize.width > 0, initialSize.height > 0 else {
            NSSound.beep()
            return
        }

        let origin = PinImageLayout.cascadedOrigin(
            centeredAt: NSEvent.mouseLocation,
            size: initialSize,
            in: visibleFrame,
            index: cascadeIndex
        )
        cascadeIndex = (cascadeIndex + 1) % 6

        let panel = PinImagePanel(contentRect: NSRect(origin: origin, size: initialSize))
        panel.pinDelegate = self

        let scale = initialSize.width / image.size.width
        let imageView = PinImageView(image: image, pngData: pngData, scale: scale)
        imageView.frame = NSRect(origin: .zero, size: initialSize)
        imageView.autoresizingMask = [.width, .height]
        panel.contentView = imageView

        wire(imageView, panel: panel)

        pins.append(panel)
        panel.orderFrontRegardless()
    }

    func closeAll() {
        for panel in pins {
            panel.close()
        }
        cascadeIndex = 0
    }

    // MARK: - PinImagePanelDelegate

    func pinImagePanelDidClose(_ panel: PinImagePanel) {
        pins.removeAll { $0 === panel }
    }

    // MARK: - 动作

    private func wire(_ imageView: PinImageView, panel: PinImagePanel) {
        imageView.onClose = { [weak panel] in
            panel?.close()
        }

        imageView.onScaleChange = { [weak self, weak panel, weak imageView] newScale in
            guard let self, let panel, let imageView else { return }
            imageView.updateScale(newScale)
            let size = PinImageLayout.size(imageSize: imageView.image.size, scale: newScale)
            self.apply(size: size, to: panel)
        }

        imageView.onActualSize = { [weak self, weak panel, weak imageView] in
            guard let self, let panel, let imageView else { return }
            imageView.updateScale(1)
            let size = imageView.image.size
            self.apply(size: size, to: panel)
        }

        imageView.onFitToScreen = { [weak self, weak panel, weak imageView] in
            guard let self, let panel, let imageView, let screen = panel.screen
            else { return }
            let maxSize = NSSize(
                width: screen.visibleFrame.width * PinImageLayout.maxScreenRatio,
                height: screen.visibleFrame.height * PinImageLayout.maxScreenRatio
            )
            let size = PinImageLayout.fittedSize(
                imageSize: imageView.image.size, maxSize: maxSize)
            guard size.width > 0 else { return }
            imageView.updateScale(size.width / imageView.image.size.width)
            self.apply(size: size, to: panel)
        }

        imageView.onCopy = { [weak imageView] in
            guard let imageView else { return }
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setData(imageView.pngData, forType: .png)
            ClipboardService.shared.syncChangeCount()
        }

        imageView.onSave = { [weak self, weak imageView] in
            guard let imageView else { return }
            self?.save(imageView)
        }
    }

    /// 以窗口中心为锚点调整尺寸，并保证不超出屏幕。
    private func apply(size: NSSize, to panel: PinImagePanel) {
        guard size.width > 0, size.height > 0 else { return }
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        let screenFrame = (panel.screen ?? screenUnderMouse())?.visibleFrame ?? panel.frame
        let origin = PinImageLayout.origin(
            centeredAt: center, size: size, in: screenFrame)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)

        if let contentView = panel.contentView {
            contentView.frame = NSRect(origin: .zero, size: size)
        }
    }

    private func save(_ imageView: PinImageView) {
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.png]
        savePanel.canCreateDirectories = true
        savePanel.nameFieldStringValue = Self.defaultFileName()

        let previousApp = NSWorkspace.shared.frontmostApplication
        NSApp.activate(ignoringOtherApps: true)
        savePanel.begin { response in
            defer {
                if let previousApp,
                    previousApp.bundleIdentifier != Bundle.main.bundleIdentifier
                {
                    previousApp.activate(options: [])
                }
            }

            guard response == .OK, let url = savePanel.url else { return }
            do {
                try imageView.pngData.write(to: url, options: .atomic)
            } catch {
                NSSound.beep()
                print("[PinImageManager] Failed to save pinned image: \(error)")
            }
        }
    }

    private func screenUnderMouse() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first {
            NSMouseInRect(mouseLocation, $0.frame, false)
        } ?? NSScreen.main ?? NSScreen.screens.first
    }

    private static func defaultFileName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "贴图 \(formatter.string(from: Date())).png"
    }
}
