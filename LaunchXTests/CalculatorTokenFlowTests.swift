import AppKit
import XCTest

@testable import LaunchX

/// Rad/Deg 双段开关:默认隐藏、强调态切换、同组换行不拆段(视图默认 MainActor 隔离,用 async 用例)
@MainActor
final class CalculatorTokenFlowTests: XCTestCase {

    private func makeFlow() -> CalculatorTokenFlowView {
        let flow = CalculatorTokenFlowView(frame: NSRect(x: 0, y: 0, width: 600, height: 60))
        flow.setTokens([
            ("sin(", "sin("), ("cos(", "cos("), ("tan(", "tan("),
            ("ln(", "ln("), ("log(", "log("),
        ])
        return flow
    }

    func testAngleGroupHiddenByDefault() async {
        let flow = makeFlow()
        XCTAssertTrue(flow.isAngleGroupHidden)
        XCTAssertTrue(flow.angleUnitButtons.isEmpty)
    }

    func testAngleGroupShowsBothSegmentsWithSingleEmphasis() async {
        let flow = makeFlow()
        flow.setAngleUnit(.degrees)
        flow.setAngleGroupHidden(false)

        XCTAssertEqual(flow.angleUnitButtons.count, 2)
        XCTAssertEqual(flow.angleUnitButtons[.radians]?.title, "Rad")
        XCTAssertEqual(flow.angleUnitButtons[.degrees]?.title, "Deg")
        // 双段常驻,仅当前模式强调
        XCTAssertEqual(flow.angleUnitButtons[.radians]?.isEmphasized, false)
        XCTAssertEqual(flow.angleUnitButtons[.degrees]?.isEmphasized, true)

        flow.setAngleUnit(.radians)
        XCTAssertEqual(flow.angleUnitButtons[.radians]?.isEmphasized, true)
        XCTAssertEqual(flow.angleUnitButtons[.degrees]?.isEmphasized, false)
    }

    func testAngleGroupLaysSegmentsOnOneRow() async throws {
        let flow = makeFlow()
        flow.setAngleUnit(.degrees)
        flow.setAngleGroupHidden(false)
        flow.frame = NSRect(x: 0, y: 0, width: 600, height: 60)
        flow.layoutSubtreeIfNeeded()

        let rad = try XCTUnwrap(flow.angleUnitButtons[.radians])
        let deg = try XCTUnwrap(flow.angleUnitButtons[.degrees])
        XCTAssertEqual(rad.frame.minY, deg.frame.minY, "双段必须同一行")
        XCTAssertEqual(
            deg.frame.minX, rad.frame.maxX + 4, accuracy: 0.5, "组内间距 4pt,不被换行拆开")
    }

    func testHiddenGroupDoesNotAffectLayout() async throws {
        let flow = CalculatorTokenFlowView(frame: NSRect(x: 0, y: 0, width: 160, height: 60))
        flow.setTokens([("sin(", "sin("), ("cos(", "cos("), ("e", "e")])
        flow.setAngleUnit(.degrees)
        flow.setAngleGroupHidden(false)
        // 窄容器:可见的开关组必然换到第二行
        flow.frame = NSRect(x: 0, y: 0, width: 160, height: 60)
        flow.layoutSubtreeIfNeeded()

        let deg = try XCTUnwrap(flow.angleUnitButtons[.degrees])
        let firstToken = try XCTUnwrap(flow.subviews.first)
        // AppKit 左下原点:换到第二行的子项 y 更小
        XCTAssertLessThan(deg.frame.minY, firstToken.frame.minY, "可见时开关组换行")

        // 隐藏后开关不参与布局,所有 token 保持首行
        flow.setAngleGroupHidden(true)
        flow.layoutSubtreeIfNeeded()
        XCTAssertTrue(flow.angleUnitButtons.values.allSatisfy(\.isHidden))
        for case let button as CalculatorTokenButton in flow.subviews
        where flow.angleUnitButtons.values.contains(where: { $0 === button }) == false {
            XCTAssertEqual(button.frame.minY, firstToken.frame.minY, "隐藏后 token 布局不受开关影响")
        }
    }
}
