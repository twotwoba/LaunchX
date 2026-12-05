import AppKit

/// 贴图浮窗的尺寸与定位计算（纯几何，便于单测）。
struct PinImageLayout {

    /// 初始显示时较短边的最小值，避免极小图片贴出后无法点中。
    static let minSide: CGFloat = 48

    /// 初始显示时最多占据屏幕可视区域的 70%。
    static let maxScreenRatio: CGFloat = 0.7

    /// 连续贴多张时的错位步长。
    static let cascadeStep: CGFloat = 24

    /// 初始适配尺寸：保持比例、不放大超过 1:1、不超过 maxSize；极端长宽比时优先保证不超出屏幕。
    static func fittedSize(imageSize: NSSize, maxSize: NSSize) -> NSSize {
        guard imageSize.width > 0, imageSize.height > 0,
            maxSize.width > 0, maxSize.height > 0
        else { return .zero }

        let fitScale = min(1, maxSize.width / imageSize.width, maxSize.height / imageSize.height)
        let shortestSide = min(imageSize.width, imageSize.height)
        let minSideScale = minSide / shortestSide
        let upperScale = min(maxSize.width / imageSize.width, maxSize.height / imageSize.height)
        let scale = min(max(fitScale, minSideScale), upperScale)

        return NSSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    /// 按倍率计算窗口尺寸（1.0 = 图片自身尺寸）。
    static func size(imageSize: NSSize, scale: CGFloat) -> NSSize {
        guard imageSize.width > 0, imageSize.height > 0, scale > 0 else { return .zero }
        return NSSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    /// 以光标为图片中心定位，并钳制在屏幕可视区域内。
    static func origin(centeredAt point: NSPoint, size: NSSize, in screenFrame: NSRect)
        -> NSPoint
    {
        var x = point.x - size.width / 2
        var y = point.y - size.height / 2

        if size.width >= screenFrame.width {
            x = screenFrame.minX
        } else {
            x = min(max(x, screenFrame.minX), screenFrame.maxX - size.width)
        }

        if size.height >= screenFrame.height {
            y = screenFrame.minY
        } else {
            y = min(max(y, screenFrame.minY), screenFrame.maxY - size.height)
        }

        return NSPoint(x: x, y: y)
    }

    /// 多张连续贴图时按阶梯错位，避免完全重叠；错位后仍受屏幕边界钳制。
    static func cascadedOrigin(
        centeredAt point: NSPoint, size: NSSize, in screenFrame: NSRect, index: Int
    ) -> NSPoint {
        guard index > 0 else {
            return origin(centeredAt: point, size: size, in: screenFrame)
        }

        let step = cascadeStep * CGFloat(index % 6)
        let offsetPoint = NSPoint(x: point.x + step, y: point.y - step)
        return origin(centeredAt: offsetPoint, size: size, in: screenFrame)
    }
}
