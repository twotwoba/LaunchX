import AppKit

// MARK: - 面板玻璃底配方
//
// 搜索 / 剪贴板 / AI 翻译三个浮动面板共用的背景配方（此前三处各自手写，已收敛到这里）：
// - 亮色外观：.clear 玻璃 + PanelBackgroundColor 染色（PR #22 曾整体改为 .regular，
//   亮色下系统白底过重、丢失原有通透感，现按外观回退）；
// - 暗色外观：.regular 系统玻璃（#22 引入，系统自适应底色），滑块直接控制玻璃视图
//   整体 alpha——黑色 tint 只会「更黑」不会「更透」，无法表达真正的透明度。
// 不透明度由设置页「面板透明度」滑块（panelGlassOpacity）控制，三个面板统一生效。
enum PanelGlassStyle {

    /// 不透明度 UserDefaults 键（Double，0.3–1.0）
    static let opacityKey = "panelGlassOpacity"
    /// 滑块范围：30%（最通透）— 100%（不透明）
    static let opacityRange: ClosedRange<Double> = 0.3...1.0
    /// 默认 90%，与 PanelBackgroundColor 亮色变体的原始 alpha 一致
    static let defaultOpacity: Double = 0.9
    /// 配方变化通知：设置页拖动滑块 / 导入备份时发布，面板收到后重应用配方
    static let didChangeNotification = Notification.Name("panelGlassStyleDidChange")

    // MARK: 不透明度

    /// 读取当前不透明度；缺省、越界或类型不符回落默认值。
    static func opacity(from defaults: UserDefaults = .standard) -> Double {
        guard let value = defaults.object(forKey: opacityKey) as? Double,
            opacityRange.contains(value)
        else { return defaultOpacity }
        return value
    }

    // MARK: 应用配方

    /// 液态玻璃（macOS 26+）：按外观选 style 与 tint，透明度通过 tint alpha 生效。
    @available(macOS 26.0, *)
    static func apply(
        to glassView: NSGlassEffectView,
        appearance: NSAppearance,
        opacity value: Double? = nil
    ) {
        let value = value ?? opacity()
        if isDarkAppearance(appearance) {
            // 暗色：regular 系统玻璃 + 玻璃视图整体淡出。
            // 不能用黑色 tint 表达透明度—— tint 只会压暗、玻璃模糊材质不变，
            // 滑块调低只会「更黑」；淡出整个视图才能让壁纸真正透出来。
            glassView.style = .regular
            glassView.tintColor = nil
            glassView.alphaValue = CGFloat(value)
        } else {
            // 亮色：clear 玻璃 + PanelBackgroundColor 染色，alpha 即不透明度
            glassView.style = .clear
            glassView.tintColor = lightTint(opacity: value)
            glassView.alphaValue = 1
        }
    }

    /// 非玻璃模式（旧系统 / 关闭液态玻璃）：毛玻璃材质，透明度用视图 alpha。
    static func apply(
        to effectView: NSVisualEffectView,
        appearance: NSAppearance,
        opacity value: Double? = nil
    ) {
        effectView.material = .hudWindow
        effectView.alphaValue = CGFloat(value ?? opacity())
    }

    // MARK: - 内部

    /// 亮色染色：PanelBackgroundColor 亮色变体的 RGB + 滑块 alpha。
    /// withAlphaComponent 会丢失动态色行为，所以固定在亮色外观下解析出具体分量。
    static func lightTint(opacity value: Double) -> NSColor? {
        guard let base = NSColor(named: "PanelBackgroundColor") else { return nil }
        var resolved: NSColor?
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            resolved = base.usingColorSpace(.sRGB)
        }
        guard let srgb = resolved else { return nil }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        srgb.getRed(&r, green: &g, blue: &b, alpha: &a)
        return NSColor(red: r, green: g, blue: b, alpha: CGFloat(value))
    }

    /// 判断目标外观是否为暗色（面板跟随系统外观，无独立覆盖）
    private static func isDarkAppearance(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}
