import AppKit

/// AppKit 通用卡片背景：动态解析明暗色，外观切换时自动重绘。
final class RoundedCardView: NSView {
    var fillColor: NSColor = LaunchXTheme.Color.cardFill
    var strokeColor: NSColor = LaunchXTheme.Color.cardStroke
    var cornerRadiusValue: CGFloat = LaunchXTheme.Radius.row

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(
            roundedRect: rect, xRadius: cornerRadiusValue, yRadius: cornerRadiusValue)
        fillColor.setFill()
        path.fill()
        strokeColor.setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// 共享视觉 token —— 对齐 TinyCast 的克制、通透质感。
enum LaunchXTheme {

    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let sm: CGFloat = 6
        static let md: CGFloat = 8
        static let lg: CGFloat = 10
        static let xl: CGFloat = 12
        static let rowInset: CGFloat = 8
        static let rowContentInset: CGFloat = 8
        /// 设置面板内容区外边距
        static let settingsPane: CGFloat = 20
        /// 设置面板卡片间距
        static let cardGap: CGFloat = 16
    }

    enum Radius {
        static let panel: CGFloat = 26
        static let row: CGFloat = 10
        static let keyCap: CGFloat = 6
        static let badge: CGFloat = 6
        /// 设置卡片圆角
        static let card: CGFloat = 12
    }

    enum Size {
        static let searchHeaderHeight: CGFloat = 68
        static let rowHeight: CGFloat = 44
        static let sectionHeaderHeight: CGFloat = 28
        static let icon: CGFloat = 26
        static let keyCap: CGFloat = 18
        /// 设置页侧边栏宽度
        static let sidebarWidth: CGFloat = 200
    }

    enum Typography {
        static let searchField: CGFloat = 20
        static let rowTitle: CGFloat = 13
        static let rowTitleStrong: CGFloat = 14
        static let rowSecondary: CGFloat = 11
        static let sectionHeader: CGFloat = 11
        static let keyCap: CGFloat = 11
        static let hint: CGFloat = 11
    }

    enum Color {
        /// 选中态：一层中性半透明，而不是整块强调色 —— TinyCast 的做法。
        static let selectionFill = adaptive(
            dark: NSColor.white.withAlphaComponent(0.10),
            light: NSColor.black.withAlphaComponent(0.09))
        static let rowHover = adaptive(
            dark: NSColor.white.withAlphaComponent(0.05),
            light: NSColor.black.withAlphaComponent(0.045))
        static let controlSurface = adaptive(
            dark: NSColor.white.withAlphaComponent(0.10),
            light: NSColor.black.withAlphaComponent(0.08))
        static let border = adaptive(
            dark: NSColor.white.withAlphaComponent(0.20),
            light: NSColor.black.withAlphaComponent(0.18))
        static let separator = adaptive(
            dark: NSColor.white.withAlphaComponent(0.08),
            light: NSColor.black.withAlphaComponent(0.10))
        /// 设置页卡片：极淡的底色 + 细描边，不做厚重分组框。
        static let cardFill = adaptive(
            dark: NSColor.white.withAlphaComponent(0.05),
            light: NSColor.black.withAlphaComponent(0.04))
        static let cardStroke = adaptive(
            dark: NSColor.white.withAlphaComponent(0.10),
            light: NSColor.black.withAlphaComponent(0.10))

        static func adaptive(dark: NSColor, light: NSColor) -> NSColor {
            NSColor(name: nil) { appearance in
                let match = appearance.bestMatch(from: [.aqua, .darkAqua])
                return match == .darkAqua ? dark : light
            }
        }
    }
}
