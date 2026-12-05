import Cocoa

protocol PinImagePanelDelegate: AnyObject {
    func pinImagePanelDidClose(_ panel: PinImagePanel)
}

/// 贴图浮窗：无边框、置顶、跨 Space，不抢当前应用的焦点。
final class PinImagePanel: NSPanel {

    weak var pinDelegate: PinImagePanelDelegate?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )

        level = .floating
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .ignoresCycle,
        ]

        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = false
        animationBehavior = .none
        isRestorable = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            close()
            return
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    override func close() {
        super.close()
        pinDelegate?.pinImagePanelDidClose(self)
    }
}
