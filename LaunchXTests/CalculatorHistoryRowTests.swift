import AppKit
import XCTest

@testable import LaunchX

/// 历史行:单行富文本排版、标签铺满行宽(防截断回归)与点击分区判定
/// (NSView 子类默认 MainActor 隔离,按项目约定用 async 用例避免同步释放崩溃)
@MainActor
final class CalculatorHistoryRowTests: XCTestCase {

    private func makeRow(expression: String = "400*123", result: String = "49200") -> CalculatorHistoryRowView {
        let entry = CalculatorHistoryEntry(
            expression: expression, result: result, recordedAt: Date())
        return CalculatorHistoryRowView(entry: entry)
    }

    func testLineTextIsSingleLeftAlignedLabel() async {
        let row = makeRow()
        XCTAssertEqual(row.lineLabel.attributedStringValue.string, "400*123  =  49200")
        XCTAssertEqual(row.expression, "400*123")
        XCTAssertEqual(row.result, "49200")
    }

    func testLabelFillsRowWidthWithoutTruncation() async {
        let row = makeRow()
        row.frame = NSRect(x: 0, y: 0, width: 610, height: 28)
        row.layoutSubtreeIfNeeded()
        let textWidth = row.lineLabel.attributedStringValue.size().width
        // 标签铺满行宽且宽于文字(旧实现按文字宽度收紧 + 头部截断,亚像素差即吞掉结果开头数字)
        XCTAssertGreaterThan(row.lineLabel.frame.width, textWidth + 1)
        XCTAssertEqual(row.lineLabel.frame.minX, CalculatorHistoryRowView.horizontalPadding)
    }

    func testHitZoneSplitsAroundResultText() async {
        let widths = CalculatorHistoryRowView.zoneWidths(expression: "400*123", result: "49200")
        let rowWidth: CGFloat = 610
        let pad = CalculatorHistoryRowView.horizontalPadding

        // 分隔线中点以左命中表达式
        XCTAssertEqual(
            CalculatorHistoryRowView.hitZone(
                x: pad + widths.expression, widths: widths, rowWidth: rowWidth),
            .expression)
        // 结果文字命中复制
        let resultStart = pad + widths.expression + widths.separator
        XCTAssertEqual(
            CalculatorHistoryRowView.hitZone(
                x: resultStart + widths.result / 2, widths: widths, rowWidth: rowWidth),
            .result)
        // 结果右侧空白归表达式(空白点击按回填处理,避免误复制)
        let textEnd = pad + widths.expression + widths.separator + widths.result
        XCTAssertEqual(
            CalculatorHistoryRowView.hitZone(
                x: textEnd + 50, widths: widths, rowWidth: rowWidth),
            .expression)
    }

    func testHitZoneTruncatedKeepsResultAtTail() async {
        let widths = CalculatorHistoryRowView.zoneWidths(
            expression: String(repeating: "1234567890+", count: 12), result: "49200")
        let rowWidth: CGFloat = 610
        let pad = CalculatorHistoryRowView.horizontalPadding
        let contentWidth = rowWidth - pad * 2
        XCTAssertGreaterThan(
            widths.expression + widths.separator + widths.result, contentWidth,
            "前置条件:构造的超长表达式在 610pt 下应触发中间省略")

        // 行尾结果宽度内命中复制,其余命中回填
        XCTAssertEqual(
            CalculatorHistoryRowView.hitZone(
                x: rowWidth - pad - widths.result / 2, widths: widths, rowWidth: rowWidth),
            .result)
        XCTAssertEqual(
            CalculatorHistoryRowView.hitZone(x: pad + 5, widths: widths, rowWidth: rowWidth),
            .expression)
    }
}
