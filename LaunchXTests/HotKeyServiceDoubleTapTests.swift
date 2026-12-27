import AppKit
import XCTest

@testable import LaunchX

/// 双击修饰键监听的「临时暂停 + 自动恢复」单元测试（Issue #23）。
///
/// 看门狗触发保护时必须走 `pauseDoubleTapTemporarily`（暂停一段时间后自动重建监听），
/// 而不是永久移除监听——否则睡眠唤醒误判一次，双击 ⌘ 唤起就永久失效。
///
/// 注意：全程不调用 `enableDoubleTapModifier`（会写真实 UserDefaults 的
/// `hotKeyUseDoubleTap`），只直接改内存状态并安装/移除监听。
@MainActor
final class HotKeyServiceDoubleTapTests: XCTestCase {

    private let service = HotKeyService.shared

    // 保存现场，tearDown 还原，避免污染单例状态影响其他测试
    private var savedUseDoubleTap = false
    private var savedModifier = DoubleTapModifier.command
    private var savedPauseSeconds: TimeInterval = 30
    private var savedIsSuspended = false
    private var savedStormPaused = false
    private var savedOnHotKeyPressed: (() -> Void)?

    override func setUp() {
        super.setUp()
        savedUseDoubleTap = service.useDoubleTapModifier
        savedModifier = service.doubleTapModifier
        savedPauseSeconds = service.doubleTapStormPauseSeconds
        savedIsSuspended = service.isSuspended
        savedStormPaused = service.doubleTapStormPaused
        savedOnHotKeyPressed = service.onHotKeyPressed

        service.doubleTapStormPauseSeconds = 1.0  // 缩短等待
        service.doubleTapModifier = .command
    }

    override func tearDown() {
        // 取消未执行的恢复任务，再还原状态与监听
        service.doubleTapStormResumeWork?.cancel()
        service.doubleTapStormResumeWork = nil
        service.doubleTapStormPaused = savedStormPaused
        service.isSuspended = savedIsSuspended
        service.useDoubleTapModifier = savedUseDoubleTap
        service.doubleTapModifier = savedModifier
        service.doubleTapStormPauseSeconds = savedPauseSeconds
        service.onHotKeyPressed = savedOnHotKeyPressed
        service.previousFlags = []
        service.stopDoubleTapMonitoring()
        super.tearDown()
    }

    /// 进入双击 ⌘ 模式（只改内存状态，不写 UserDefaults）
    private func enterDoubleTapMode() {
        service.useDoubleTapModifier = true
        service.lastModifierPressTime = nil
        service.lastPressedModifier = nil
        service.previousFlags = []
        service.startDoubleTapMonitoring()
    }

    /// 等待暂停到期（暂停时长 1.0s，等 1.8s 留足余量）
    private func waitForPauseToExpire() {
        let expiry = expectation(description: "暂停到期自动恢复")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { expiry.fulfill() }
        wait(for: [expiry], timeout: 5)
    }

    /// 用 CGEvent 构造 flagsChanged 的 NSEvent（比 NSEvent.keyEvent(with:) 更可控）。
    /// 虚拟键码 55 = kVK_Command（测试 target 不引入 Carbon，直接用字面量）。
    private func makeCommandFlagsEvent(commandDown: Bool) -> NSEvent? {
        guard
            let cg = CGEvent(
                keyboardEventSource: nil, virtualKey: CGKeyCode(55), keyDown: commandDown)
        else { return nil }
        cg.type = CGEventType.flagsChanged
        cg.flags = commandDown ? CGEventFlags.maskCommand : CGEventFlags()
        return NSEvent(cgEvent: cg)
    }

    /// 模拟「按下 ⌘ → 松开 → 再按下」的双击序列，返回回调是否被触发
    @discardableResult
    private func sendDoubleTapSequence() -> Bool {
        var fired = false
        service.onHotKeyPressed = { fired = true }

        guard
            let down1 = makeCommandFlagsEvent(commandDown: true),
            let up = makeCommandFlagsEvent(commandDown: false),
            let down2 = makeCommandFlagsEvent(commandDown: true)
        else {
            XCTFail("无法构造合成 flagsChanged 事件")
            return false
        }

        service.handleFlagsChanged(down1)
        service.handleFlagsChanged(up)
        service.handleFlagsChanged(down2)

        // 双击成功后回调经 DispatchQueue.main.async 派发，泵一下 run loop 再读取
        let dispatched = expectation(description: "onHotKeyPressed 异步派发")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { dispatched.fulfill() }
        wait(for: [dispatched], timeout: 2)
        return fired
    }

    // MARK: - 暂停与自动恢复

    /// 暂停后监听被移除，到期后自动重建，且双击检测仍可用（Issue #23 核心）
    func testPauseRemovesMonitorsAndAutoResumesDetection() {
        enterDoubleTapMode()
        XCTAssertNotNil(service.globalFlagsMonitor, "前置条件：监听已安装")

        service.pauseDoubleTapTemporarily()
        XCTAssertTrue(service.doubleTapStormPaused)
        XCTAssertNil(service.globalFlagsMonitor, "暂停期间监听应被移除")
        XCTAssertNil(service.localFlagsMonitor, "暂停期间监听应被移除")

        waitForPauseToExpire()

        XCTAssertFalse(service.doubleTapStormPaused)
        XCTAssertNotNil(service.globalFlagsMonitor, "到期后监听应自动重建")
        XCTAssertNotNil(service.localFlagsMonitor, "到期后监听应自动重建")

        // 恢复后双击检测仍然可用（暂停前版本这里是永久失效）
        XCTAssertTrue(sendDoubleTapSequence(), "恢复后双击 ⌘ 应能触发回调")
    }

    /// 暂停期间正处于快捷键录制（isSuspended）：到期不抢跑，由 resumeAllHotKeys 重启
    func testPauseDuringRecordingDoesNotResumeOnItsOwn() {
        enterDoubleTapMode()
        service.isSuspended = true

        service.pauseDoubleTapTemporarily()
        XCTAssertTrue(service.doubleTapStormPaused)

        waitForPauseToExpire()

        let state =
            "paused=\(service.doubleTapStormPaused), isSuspended=\(service.isSuspended), "
            + "useDT=\(service.useDoubleTapModifier), pendingWork=\(service.doubleTapStormResumeWork != nil)"
        XCTAssertFalse(service.doubleTapStormPaused, "暂停标记应到期清除 [\(state)]")
        XCTAssertTrue(service.isSuspended, "isSuspended 被外部复位 [\(state)]")
        XCTAssertNil(service.globalFlagsMonitor, "录制期间不得自行重建监听 [\(state)]")
        XCTAssertNil(service.localFlagsMonitor, "录制期间不得自行重建监听 [\(state)]")
    }

    /// 已切回传统快捷键模式（useDoubleTapModifier == false）：看门狗调用应整体跳过
    func testPauseIsNoOpInNormalHotKeyMode() {
        service.useDoubleTapModifier = false

        service.pauseDoubleTapTemporarily()

        XCTAssertFalse(service.doubleTapStormPaused, "传统模式下不应进入暂停状态")
        XCTAssertNil(service.doubleTapStormResumeWork, "传统模式下不应安排恢复任务")
        XCTAssertNil(service.globalFlagsMonitor, "传统模式下本就没有监听")
    }

    // MARK: - 风暴保护路径（重命名后的行为回归）

    /// 高频 flagsChanged 风暴（> 30 次/秒）仍会触发临时暂停（原风暴保护行为不变）
    func testFlagsStormStillTriggersTemporaryPause() {
        enterDoubleTapMode()

        // FlagsStormDetector 默认 1s 窗口阈值 30，连发 31 个按下事件
        guard let down = makeCommandFlagsEvent(commandDown: true) else {
            XCTFail("无法构造合成 flagsChanged 事件")
            return
        }
        for _ in 0..<31 {
            service.handleFlagsChanged(down)
        }

        XCTAssertTrue(service.doubleTapStormPaused, "风暴应触发临时暂停")
        XCTAssertNil(service.globalFlagsMonitor, "暂停期间监听应被移除")
    }
}
