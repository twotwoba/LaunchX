import AppKit
import XCTest

@testable import LaunchX

@MainActor
final class SearchPanelRenderingTests: XCTestCase {
    // 只加载面板布局，避免覆盖全局快捷键和面板回调。
    private final class LayoutController: SearchPanelViewController {
        override func viewDidLoad() {
            setupUI()
        }
    }

    func testCaretAndTagStayCenteredWhenPanelExpands() async throws {
        let panel = LayoutController()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 650, height: panel.headerHeight),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = panel.view
        defer { window.makeFirstResponder(nil) }

        for height in [panel.headerHeight, 500] {
            panel.contentHeightConstraint?.constant = height
            window.setContentSize(NSSize(width: 650, height: height))
            panel.view.layoutSubtreeIfNeeded()
            XCTAssertTrue(window.makeFirstResponder(panel.searchField))
            let editor = try XCTUnwrap(panel.searchField.currentEditor() as? NSTextView)
            let caret = editor.firstRect(forCharacterRange: NSRange(location: 0, length: 0),
                                         actualRange: nil)
            let centerY = height - panel.headerHeight / 2
            XCTAssertEqual(window.convertFromScreen(caret).midY, centerY, accuracy: 1)
            XCTAssertEqual(panel.ideTagView.frame.midY, centerY, accuracy: 0.5)
        }
    }

    func testPanelClipsBackgroundAndContentAcrossResizes() async throws {
        let panel = LayoutController()
        let window = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 650, height: panel.headerHeight))
        window.contentView = panel.view
        panel.results = [.init(name: "Test", path: "/Test", icon: NSImage(), isDirectory: false)]
        let root = try XCTUnwrap(panel.view.layer)
        for expanded in [false, true, false] {
            panel.updateWindowHeight(expanded: expanded)
            panel.view.layoutSubtreeIfNeeded()
            XCTAssertEqual(root.bounds.height, expanded ? 500 : panel.headerHeight)
            XCTAssertTrue(root.masksToBounds)
            XCTAssertEqual(root.cornerRadius, LaunchXTheme.Radius.panel)
            XCTAssertEqual(root.cornerCurve, .continuous)
            for child in [panel.visualEffectView, panel.glassEffectView, panel.contentView].compactMap({ $0 }) {
                XCTAssertTrue(child.superview === panel.view)
                XCTAssertEqual(child.frame, panel.view.bounds)
            }
        }
    }

    func testSettingsEntryIsSelectedAndKeepsSystemResults() async {
        let panel = LayoutController()
        _ = panel.view
        let system = SearchResult(
            name: "系统设置", path: "/System/Applications/System Settings.app",
            icon: NSImage(), isDirectory: false)
        for query in ["设置", "应用设置", " LaunchX 设置 ", "Settings", "shezhi"] {
            panel.searchField.stringValue = query
            panel.finalizeSearch(query: query, searchResults: [system])
            XCTAssertEqual(panel.results.first, SearchPanelViewController.settingsEntry)
            XCTAssertEqual(panel.selectedIndex, 0)
            XCTAssertTrue(panel.results.contains(system))
        }
        for query in ["系统设置", "网络设置", "System Settings"] {
            panel.searchField.stringValue = query
            panel.finalizeSearch(query: query, searchResults: [system])
            XCTAssertFalse(panel.results.contains(SearchPanelViewController.settingsEntry))
        }
    }

    func testGlassRecipeFollowsAppearanceAndOpacity() async throws {
        guard #available(macOS 26.0, *) else { throw XCTSkip("需要 macOS 26") }
        let panel = LayoutController()
        _ = panel.view
        let glass = try XCTUnwrap(panel.glassEffectView as? NSGlassEffectView)
        XCTAssertEqual(glass.cornerRadius, LaunchXTheme.Radius.panel)

        // 亮色：clear 玻璃 + PanelBackgroundColor 染色，alpha 即不透明度
        let light = try XCTUnwrap(NSAppearance(named: .aqua))
        PanelGlassStyle.apply(to: glass, appearance: light, opacity: 0.9)
        XCTAssertEqual(glass.style, .clear)
        XCTAssertEqual(try XCTUnwrap(glass.tintColor).alphaComponent, 0.9, accuracy: 0.01)

        // 暗色：regular 系统玻璃，滑块直接淡出玻璃视图（真正的透明度）
        let dark = try XCTUnwrap(NSAppearance(named: .darkAqua))
        PanelGlassStyle.apply(to: glass, appearance: dark, opacity: 0.9)
        XCTAssertEqual(glass.style, .regular)
        XCTAssertNil(glass.tintColor)
        XCTAssertEqual(glass.alphaValue, 0.9, accuracy: 0.01)
    }
}
