import AppKit
import XCTest

@testable import LaunchX

/// PanelGlassStyle 纯函数回归：透明度解析容错、亮/暗玻璃配方、毛玻璃视图 alpha。
@MainActor
final class PanelGlassStyleTests: XCTestCase {

    /// 独立 defaults 域，避免污染宿主应用配置
    private func makeDefaults(_ values: [String: Any] = [:]) -> UserDefaults {
        let suiteName = "PanelGlassStyleTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defaults.removePersistentDomain(forName: suiteName)
        for (key, value) in values {
            defaults.set(value, forKey: key)
        }
        return defaults
    }

    // MARK: - 透明度解析

    func testOpacityFallsBackToDefaultOnMissingOrInvalidValue() {
        // 未设置 → 默认
        XCTAssertEqual(
            PanelGlassStyle.opacity(from: makeDefaults()), PanelGlassStyle.defaultOpacity)
        // 合法值原样返回
        XCTAssertEqual(
            PanelGlassStyle.opacity(from: makeDefaults([PanelGlassStyle.opacityKey: 0.5])),
            0.5, accuracy: 0.0001)
        // 越界回落默认
        XCTAssertEqual(
            PanelGlassStyle.opacity(from: makeDefaults([PanelGlassStyle.opacityKey: 0.1])),
            PanelGlassStyle.defaultOpacity)
        XCTAssertEqual(
            PanelGlassStyle.opacity(from: makeDefaults([PanelGlassStyle.opacityKey: 1.5])),
            PanelGlassStyle.defaultOpacity)
        // 类型不符回落默认
        XCTAssertEqual(
            PanelGlassStyle.opacity(from: makeDefaults([PanelGlassStyle.opacityKey: "abc"])),
            PanelGlassStyle.defaultOpacity)
    }

    // MARK: - 液态玻璃配方

    func testLightGlassTintAlphaFollowsOpacity() throws {
        guard #available(macOS 26.0, *) else { throw XCTSkip("需要 macOS 26") }
        let glass = NSGlassEffectView()
        let light = try XCTUnwrap(NSAppearance(named: .aqua))
        var previousAlpha: CGFloat = -1
        for value: Double in [0.3, 0.5, 0.7, 0.9, 1.0] {
            PanelGlassStyle.apply(to: glass, appearance: light, opacity: value)
            XCTAssertEqual(glass.style, .clear)
            XCTAssertEqual(glass.alphaValue, 1, accuracy: 0.001, "亮色透明度走染色 alpha，视图本身不淡出")
            let alpha = try XCTUnwrap(glass.tintColor).alphaComponent
            XCTAssertEqual(alpha, CGFloat(value), accuracy: 0.01)
            XCTAssertGreaterThan(alpha, previousAlpha, "滑块调低应更通透（alpha 单调递减）")
            previousAlpha = alpha
        }
    }

    func testDarkGlassFadesGlassViewForRealTransparency() throws {
        guard #available(macOS 26.0, *) else { throw XCTSkip("需要 macOS 26") }
        let glass = NSGlassEffectView()
        let dark = try XCTUnwrap(NSAppearance(named: .darkAqua))

        // 暗色：滑块直接控制玻璃视图整体 alpha——黑色 tint 只会更黑不会更透
        PanelGlassStyle.apply(to: glass, appearance: dark, opacity: PanelGlassStyle.defaultOpacity)
        XCTAssertEqual(glass.style, .regular)
        XCTAssertNil(glass.tintColor)
        XCTAssertEqual(glass.alphaValue, PanelGlassStyle.defaultOpacity, accuracy: 0.001)

        PanelGlassStyle.apply(to: glass, appearance: dark, opacity: 0.3)
        XCTAssertEqual(glass.style, .regular)
        XCTAssertEqual(glass.alphaValue, 0.3, accuracy: 0.001)
    }

    // MARK: - 毛玻璃（非玻璃模式）

    func testFrostedEffectAppliesMaterialAndViewAlpha() throws {
        let vev = NSVisualEffectView()
        let light = try XCTUnwrap(NSAppearance(named: .aqua))
        PanelGlassStyle.apply(to: vev, appearance: light, opacity: 0.5)
        XCTAssertEqual(vev.material, .hudWindow)
        XCTAssertEqual(vev.alphaValue, 0.5, accuracy: 0.001)
    }
}
