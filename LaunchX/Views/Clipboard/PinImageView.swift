import Cocoa

/// 贴图内容视图：绘制图片并处理拖动、缩放、右键菜单与快捷键。
final class PinImageView: NSView {

    let image: NSImage
    let pngData: Data

    /// 当前缩放倍率（1.0 = 图片自身尺寸）。
    private(set) var scale: CGFloat

    /// 正在拖动窗口时的起始状态。
    private var dragOrigin: NSPoint = .zero
    private var dragStartMouse: NSPoint = .zero

    var onClose: (() -> Void)?
    var onScaleChange: ((CGFloat) -> Void)?
    var onCopy: (() -> Void)?
    var onSave: (() -> Void)?
    var onActualSize: (() -> Void)?
    var onFitToScreen: (() -> Void)?

    private let cornerRadius: CGFloat = 8

    init(image: NSImage, pngData: Data, scale: CGFloat) {
        self.image = image
        self.pngData = pngData
        self.scale = scale
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 绘制

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        let path = CGPath(
            roundedRect: bounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius,
            transform: nil)
        context.addPath(path)
        context.clip()

        image.draw(
            in: bounds,
            from: NSRect(origin: .zero, size: image.size),
            operation: .sourceOver,
            fraction: 1.0,
            respectFlipped: true,
            hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
        )

        context.resetClip()
        NSColor.separatorColor.withAlphaComponent(0.6).setStroke()
        let border = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: cornerRadius,
            yRadius: cornerRadius)
        border.lineWidth = 1
        border.stroke()
    }

    // MARK: - 鼠标

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onClose?()
            return
        }

        guard let window else { return }
        // 创建时不抢焦点；用户主动点击后才接管键盘（Esc/⌘C）。
        window.makeKey()
        dragStartMouse = NSEvent.mouseLocation
        dragOrigin = window.frame.origin
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let current = NSEvent.mouseLocation
        window.setFrameOrigin(
            NSPoint(
                x: dragOrigin.x + current.x - dragStartMouse.x,
                y: dragOrigin.y + current.y - dragStartMouse.y
            ))
    }

    override func scrollWheel(with event: NSEvent) {
        let delta =
            event.hasPreciseScrollingDeltas
            ? event.scrollingDeltaY / 10 : event.scrollingDeltaY
        guard delta != 0 else { return }
        applyZoomFactor(pow(1.1, delta))
    }

    override func magnify(with event: NSEvent) {
        guard event.magnification != 0 else { return }
        applyZoomFactor(1 + event.magnification)
    }

    /// 由管理器在「实际大小 / 适应屏幕」后同步倍率。
    func updateScale(_ newScale: CGFloat) {
        scale = max(newScale, 0.01)
    }

    private func applyZoomFactor(_ factor: CGFloat) {
        guard factor > 0 else { return }
        let newScale = min(max(scale * factor, 0.05), 8)
        guard abs(newScale - scale) > 0.0001 else { return }
        scale = newScale
        onScaleChange?(newScale)
    }

    // MARK: - 右键菜单

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(
            menuItem(title: "复制图片", action: #selector(copyImage), keyEquivalent: "c"))
        menu.addItem(menuItem(title: "存储为…", action: #selector(saveImage), keyEquivalent: "s"))
        menu.addItem(.separator())
        menu.addItem(menuItem(title: "实际大小", action: #selector(useActualSize), keyEquivalent: ""))
        menu.addItem(menuItem(title: "适应屏幕", action: #selector(fitToScreen), keyEquivalent: ""))
        menu.addItem(.separator())

        let opacityItem = NSMenuItem(title: "不透明度", action: nil, keyEquivalent: "")
        let opacityMenu = NSMenu()
        for value in [100, 80, 60, 40] {
            let item = menuItem(
                title: "\(value)%", action: #selector(setOpacity(_:)), keyEquivalent: "")
            item.tag = value
            opacityMenu.addItem(item)
        }
        opacityItem.submenu = opacityMenu
        menu.addItem(opacityItem)

        menu.addItem(.separator())
        menu.addItem(menuItem(title: "关闭", action: #selector(closePin), keyEquivalent: "\u{1B}"))

        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    private func menuItem(title: String, action: Selector, keyEquivalent: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        item.isEnabled = true
        return item
    }

    @objc private func copyImage() {
        onCopy?()
    }

    @objc private func saveImage() {
        onSave?()
    }

    @objc private func useActualSize() {
        onActualSize?()
    }

    @objc private func fitToScreen() {
        onFitToScreen?()
    }

    @objc private func setOpacity(_ sender: NSMenuItem) {
        window?.alphaValue = CGFloat(sender.tag) / 100
    }

    @objc private func closePin() {
        onClose?()
    }

    // MARK: - 键盘

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        if event.keyCode == 53 {
            onClose?()
            return
        }

        if flags.contains(.command) {
            switch event.keyCode {
            case 8:  // C
                onCopy?()
                return
            case 1:  // S
                onSave?()
                return
            default:
                break
            }
        }

        super.keyDown(with: event)
    }
}
