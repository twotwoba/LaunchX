import XCTest

@testable import LaunchX

/// 主线程看门狗判定逻辑（纯函数）的单元测试。
///
/// 背景（Issue #23）：看门狗用墙钟时间差判断主线程卡死，但系统休眠期间
/// 进程整体停摆、主线程心跳同样不更新；唤醒后第一轮检测的时间差 = 睡眠时长，
/// 会被误判为阻塞并永久停掉双击修饰键唤起。修复后：检测自身出现时间空洞
/// （距上次检测 ≥ stallThreshold）时只重置基线、不判定阻塞。
///
/// 这里只测纯函数 `judge`，不创建 MainActor 实例（同步用例安全）。
final class MainThreadWatchdogTests: XCTestCase {

    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    private func date(_ offset: TimeInterval) -> Date {
        t0.addingTimeInterval(offset)
    }

    // MARK: - 正常路径

    /// 首轮检测（无上次检测时间）：即使无冷却记录也不应触发。
    func testFirstCheckIsNormal() {
        let verdict = MainThreadWatchdog.judge(
            now: date(100),
            lastTick: date(99.5),
            lastCheck: nil,
            startedAt: date(0),
            lastFiredAt: nil
        )
        XCTAssertEqual(verdict, .normal)
    }

    /// 心跳正常：判定 normal。
    func testHealthyHeartbeatIsNormal() {
        let verdict = MainThreadWatchdog.judge(
            now: date(100),
            lastTick: date(99.5),
            lastCheck: date(98),
            startedAt: date(0),
            lastFiredAt: nil
        )
        XCTAssertEqual(verdict, .normal)
    }

    /// 启动/唤醒后宽限期内不判定（心跳已停 10s 也不触发）。
    func testWithinWarmupGraceIsNormal() {
        let verdict = MainThreadWatchdog.judge(
            now: date(10),
            lastTick: date(0),
            lastCheck: date(8),
            startedAt: date(0),
            lastFiredAt: nil
        )
        XCTAssertEqual(verdict, .normal)
    }

    /// 冷却期内不重复触发（真实停滞但 120s 内已触发过）。
    func testWithinCooldownIsNormal() {
        let verdict = MainThreadWatchdog.judge(
            now: date(160),
            lastTick: date(152),
            lastCheck: date(158),
            startedAt: date(0),
            lastFiredAt: date(100)
        )
        XCTAssertEqual(verdict, .normal)
    }

    // MARK: - 真实阻塞（保护能力不能被削弱）

    /// 检测间隔正常（2s 周期）、心跳停滞 ≥ stallThreshold → 判定阻塞。
    func testRealStallIsDetected() {
        let verdict = MainThreadWatchdog.judge(
            now: date(100),
            lastTick: date(92),
            lastCheck: date(98),
            startedAt: date(0),
            lastFiredAt: nil
        )
        XCTAssertEqual(verdict, .stall(elapsed: 8))
    }

    /// 心跳停滞恰好等于阈值：判定阻塞（≥ 阈值即触发）。
    func testStallAtExactThresholdIsDetected() {
        let verdict = MainThreadWatchdog.judge(
            now: date(105),
            lastTick: date(100),
            lastCheck: date(103),
            startedAt: date(0),
            lastFiredAt: nil
        )
        XCTAssertEqual(verdict, .stall(elapsed: 5))
    }

    // MARK: - 睡眠唤醒误判防护（Issue #23 回归用例）

    /// 核心回归：Mac 睡眠 1 小时后唤醒——检测间隔出现 1 小时空洞，
    /// 心跳停滞同样 1 小时，但这是休眠造成的、不是主线程卡死，必须只重置基线。
    func testSleepHoleIsRebaselineNotStall() {
        let verdict = MainThreadWatchdog.judge(
            now: date(7200),
            lastTick: date(3600),
            lastCheck: date(3600),  // 上次检测在休眠前，空洞 = 1 小时
            startedAt: date(0),
            lastFiredAt: nil
        )
        XCTAssertEqual(verdict, .rebaseline)
    }

    /// 时间空洞优先于一切：即便还在宽限期/冷却期内，出现空洞也应重置基线。
    func testSleepHoleTakesPrecedenceOverGraceAndCooldown() {
        let verdict = MainThreadWatchdog.judge(
            now: date(7200),
            lastTick: date(0),
            lastCheck: date(3600),
            startedAt: date(7195),  // 刚唤醒，处于宽限期内
            lastFiredAt: date(7150)  // 且处于冷却期内
        )
        XCTAssertEqual(verdict, .rebaseline)
    }

    /// 检测间隔空洞恰好等于阈值：同样视为看门狗自身停摆（≥ 阈值即重置）。
    func testCheckHoleAtExactThresholdIsRebaseline() {
        let verdict = MainThreadWatchdog.judge(
            now: date(105),
            lastTick: date(99),
            lastCheck: date(100),
            startedAt: date(0),
            lastFiredAt: nil
        )
        XCTAssertEqual(verdict, .rebaseline)
    }

    // MARK: - 源码守卫

    /// 守卫测试：看门狗不得永久移除双击监听。
    ///
    /// 看门狗触发时对双击监听只能走 `pauseDoubleTapTemporarily`（暂停 + 自动恢复）。
    /// 2026-06 起的版本曾在这里直接永久移除监听且无恢复路径，睡眠唤醒误判一次
    /// 双击唤起就永久失效（Issue #23）。
    func testWatchdogMustNotPermanentlyRemoveDoubleTapMonitoring() {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // LaunchXTests/
            .deletingLastPathComponent()  // repo root
        let watchdogFile = repoRoot
            .appendingPathComponent("LaunchX/Services/Core/MainThreadWatchdog.swift")
        XCTAssertTrue(FileManager.default.fileExists(atPath: watchdogFile.path))

        let content = try? String(contentsOf: watchdogFile, encoding: .utf8)
        XCTAssertNotNil(content, "无法读取 MainThreadWatchdog.swift，守卫测试无法生效")

        // 永久移除监听的调用（无恢复路径）被禁止；临时暂停 pauseDoubleTapTemporarily 不受限制
        XCTAssertFalse(
            content?.contains("stopDoubleTapMonitoring(") ?? false,
            "MainThreadWatchdog 禁止直接移除双击监听，请改用 pauseDoubleTapTemporarily（暂停后自动恢复）"
        )
    }
}
