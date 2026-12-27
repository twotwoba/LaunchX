import Foundation

// MARK: - 主线程看门狗
//
// 背景：macOS 在用 Caps Lock 切换中/英文输入法时，系统会同步走一条
// `TSMAdjustCapsLockPressAndHold → MessageTracerLogDidSwitch → analytics_send_event_internal`
// 的遥测路径（JSON 序列化 + 同步 XPC 发送）。当用户反复/长按 Caps Lock，叠加
// analyticsd 响应迟缓或长期运行后内存膨胀，这条同步遥测会把主线程彻底卡死，
// 表现为应用无响应、CPU 飙升。
//
// 本看门狗在【独立后台队列】上周期性向主线程派发心跳，若主线程长时间
//（超过 stallThreshold）无法响应心跳，即判定主线程阻塞，自动暂停会向主线程
// RunLoop 投递回调的 CGEventTap，打破「按键 → tap 回调叠加遥测」的恶性循环。
//
// 误判防护（Issue #23）：判定前先检查「检测自身」的间隔是否出现空洞——
// 系统休眠 / 进程被挂起时，看门狗定时器与主线程心跳一起停摆，唤醒后第一轮
// 检测的时间差等于睡眠时长而非主线程卡顿时长。若不剔除这段时间，每次唤醒
// 都会误触发保护，把双击修饰键唤起等监听永久停掉。因此：
// 1. 距上次检测 ≥ stallThreshold（正常周期仅 2s）→ 只重置基线，不判定；
// 2. 收到 NSWorkspace.didWakeNotification（handleSystemDidWake）→ 重置基线
//    并重新进入 warmupGrace 宽限期。

final class MainThreadWatchdog {
    static let shared = MainThreadWatchdog()

    /// 检测间隔（秒）。后台定时器每这么久评估一次。
    let checkInterval: TimeInterval = 2.0
    /// 主线程无响应超过该阈值即判定阻塞（秒）。
    /// 正常主线程任务都是毫秒级，5s 足够保守、不会误伤正常操作。
    static let stallThreshold: TimeInterval = 5.0
    /// 启动/唤醒后的宽限期（秒），避免启动/刚从睡眠恢复时误判。
    static let warmupGrace: TimeInterval = 20.0
    /// 触发保护后的冷却时间（秒），避免在主线程持续卡顿时反复打日志/触发。
    static let retriggerCooldown: TimeInterval = 120.0

    private let queue = DispatchQueue(label: "com.launchx.mainthread.watchdog")
    private var timer: DispatchSourceTimer?
    private let lock = NSLock()

    /// 最近一次主线程心跳时间（由主线程心跳任务更新）。
    private var lastMainThreadTick: Date = Date()
    /// 最近一次检测时间（用于识别检测自身的时间空洞：休眠/挂起）。
    private var lastCheckAt: Date?
    /// 最近一次触发保护的时间（用于冷却判断）。
    private var lastFiredAt: Date?
    /// 启动时刻，用于 warmup（唤醒时重置，重新进入宽限期）。
    private var startedAt: Date = Date()
    /// 是否已至少触发过一次保护。
    private(set) var hasFired = false

    private init() {}

    // MARK: - Lifecycle

    func start() {
        queue.async { [weak self] in
            guard let self = self, self.timer == nil else { return }
            self.startedAt = Date()
            self.lastMainThreadTick = Date()
            self.hasFired = false

            // 主线程心跳任务：主线程空闲时会被调度执行，更新 tick。
            DispatchQueue.main.async { [weak self] in
                self?.recordTick()
            }

            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + self.checkInterval, repeating: self.checkInterval)
            timer.setEventHandler { [weak self] in self?.check() }
            timer.resume()
            self.timer = timer
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.timer?.cancel()
            self?.timer = nil
        }
    }

    /// 系统唤醒（NSWorkspace.didWakeNotification）时调用：重置基线并重新进入宽限期。
    /// 休眠期间进程不运行、心跳不更新，若不重置，唤醒后的第一轮检测必然误判。
    func handleSystemDidWake() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.lock.lock()
            self.startedAt = Date()
            self.lastMainThreadTick = Date()
            self.lastCheckAt = Date()
            self.lock.unlock()
            print("MainThreadWatchdog: 系统唤醒，重置基线并重新进入 \(Int(Self.warmupGrace))s 宽限期")
        }
    }

    // MARK: - 判定（纯函数，供单测）

    /// 单轮检测的判定结果。
    nonisolated enum Verdict: Equatable {
        /// 心跳正常 / 宽限期内 / 冷却期内，不触发。
        case normal
        /// 检测自身出现时间空洞（系统休眠 / 进程被挂起 / 调试器暂停），
        /// 期间主线程心跳同样停摆，不能算作阻塞——只重置基线。
        case rebaseline
        /// 主线程真实阻塞，elapsed 为心跳停滞时长。
        case stall(elapsed: TimeInterval)
    }

    /// 判定主线程是否阻塞。纯函数：无副作用，可在任意线程调用。
    /// - Parameters:
    ///   - now: 本轮检测时刻。
    ///   - lastTick: 最近一次主线程心跳时间。
    ///   - lastCheck: 上一次检测时间；nil 表示首轮检测。
    ///   - startedAt: 计时起点（启动时刻 / 最近一次唤醒 / 重置时刻）。
    ///   - lastFiredAt: 最近一次触发保护的时间（冷却判断）。
    nonisolated static func judge(
        now: Date,
        lastTick: Date,
        lastCheck: Date?,
        startedAt: Date,
        lastFiredAt: Date?
    ) -> Verdict {
        // ① 距上次检测 ≥ stallThreshold：正常周期仅 checkInterval(2s)，出现这么大的
        //    空洞只可能是看门狗自己没在跑（休眠/挂起/调试器暂停），这段时间剔除。
        if let lastCheck, now.timeIntervalSince(lastCheck) >= stallThreshold {
            return .rebaseline
        }
        // ② 启动/唤醒后宽限期内不判定。
        if now.timeIntervalSince(startedAt) < warmupGrace { return .normal }
        // ③ 主线程心跳响应正常。
        let elapsed = now.timeIntervalSince(lastTick)
        if elapsed < stallThreshold { return .normal }
        // ④ 冷却期内不重复触发。
        if let lastFiredAt, now.timeIntervalSince(lastFiredAt) < retriggerCooldown {
            return .normal
        }
        // ⑤ 真实阻塞。
        return .stall(elapsed: elapsed)
    }

    // MARK: - Internals

    private func recordTick() {
        lock.lock()
        lastMainThreadTick = Date()
        lock.unlock()
    }

    private func check() {
        let now = Date()

        // 1. 往主线程投递一次心跳。主线程若卡住，该 async 块不会被执行，tick 不会更新。
        DispatchQueue.main.async { [weak self] in
            self?.recordTick()
        }

        // 2. 评估主线程响应延迟。
        lock.lock()
        let verdict = Self.judge(
            now: now,
            lastTick: lastMainThreadTick,
            lastCheck: lastCheckAt,
            startedAt: startedAt,
            lastFiredAt: lastFiredAt
        )
        lastCheckAt = now
        let alreadyFired = hasFired
        switch verdict {
        case .rebaseline:
            // 检测自身的时间空洞（休眠/挂起）：重置基线，下一轮重新计量
            startedAt = now
            lastMainThreadTick = now
        case .stall:
            hasFired = true
            lastFiredAt = now
        case .normal:
            break
        }
        lock.unlock()

        guard case .stall(let elapsed) = verdict else { return }
        fireProtection(elapsed: elapsed, alreadyFired: alreadyFired)
    }

    /// 触发保护。注意：这里运行在后台队列，绝不能调用必须在主线程使用的 API
    /// （如 NSEvent.removeMonitor）。只做线程安全的操作。
    private func fireProtection(elapsed: TimeInterval, alreadyFired: Bool) {
        let prefix = alreadyFired ? "⚠️ 主线程持续阻塞" : "⚠️ 主线程阻塞"
        print(
            "\(prefix) \(String(format: "%.1f", elapsed))s，"
            + "疑似系统输入法切换遥测(Caps Lock)卡住主线程，"
            + "已自动暂停 CGEventTap 以尝试恢复响应。"
        )

        // CGEvent.tapEnable 与 mach port 操作线程安全；
        // 它是 Caps Lock 路径上唯一会向主线程 RunLoop 投递回调的组件，
        // 停掉它即可打断「按键 → tap 回调 → 叠加 TSM 遥测」的恶性循环。
        KeyRemapService.shared.emergencyStopByWatchdog()

        // 双击唤起的 NSEvent monitor 必须在主线程移除；主线程此刻卡住，
        // 这里只能排队，待主线程恢复后执行。走「临时暂停 + 自动恢复」，
        // 不能永久移除监听，否则误判一次双击唤起就永久失效（Issue #23）。
        DispatchQueue.main.async { [weak self] in
            guard self != nil else { return }
            HotKeyService.shared.pauseDoubleTapTemporarily()
        }
    }
}

// MARK: - flagsChanged 风暴检测器
//
// 在事件回调（CGEventTap 回调 / NSEvent monitor）进入主线程时做早期预防：
// 若 1 秒内 flagsChanged 次数超过阈值（典型场景：Caps Lock 抖动、输入法切换回环），
// 主动暂停监听一段时间，避免在系统遥测卡死前就把主线程拖垮。
// 与 MainThreadWatchdog 互补：风暴检测是「卡死前的预防」，watchdog 是「卡死后的兜底」。

final class FlagsStormDetector {
    private var timestamps: [Date] = []
    private let lock = NSLock()

    let window: TimeInterval
    let threshold: Int

    /// - Parameters:
    ///   - window: 滑动窗口长度（秒），默认 1.0s。
    ///   - threshold: 窗口内事件数超过该值即判定为风暴，默认 1 秒 30 次。
    init(window: TimeInterval = 1.0, threshold: Int = 30) {
        self.window = window
        self.threshold = threshold
    }

    /// 记录一次 flagsChanged 事件，返回当前是否已触发风暴阈值。
    /// CGEventTap 回调为单线程串行，NSEvent monitor 回调也在主线程；
    /// 这里加锁仅为跨组件复用时的安全性。
    @discardableResult
    func recordAndCheck() -> Bool {
        let now = Date()
        lock.lock()
        timestamps.removeAll { now.timeIntervalSince($0) > window }
        timestamps.append(now)
        let isStorm = timestamps.count > threshold
        lock.unlock()
        return isStorm
    }

    func reset() {
        lock.lock()
        timestamps.removeAll()
        lock.unlock()
    }
}
