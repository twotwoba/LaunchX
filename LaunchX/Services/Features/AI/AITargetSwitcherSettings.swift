import Foundation

/// 单个 AI CLI 的搜索面板 / 热键配置
struct AITargetSwitcherSettings: Codable {
    var isEnabled: Bool
    var alias: String
    var hotKeyCode: UInt32
    var hotKeyModifiers: UInt32

    static func `default`(for target: AppTarget) -> AITargetSwitcherSettings {
        AITargetSwitcherSettings(
            isEnabled: true,
            alias: target.defaultAlias,
            hotKeyCode: 0,
            hotKeyModifiers: 0
        )
    }

    private static func storageKey(for target: AppTarget) -> String {
        "aiTargetSwitcher.\(target.rawValue)"
    }

    static func load(for target: AppTarget) -> AITargetSwitcherSettings {
        if let data = UserDefaults.standard.data(forKey: storageKey(for: target)),
           let settings = try? JSONDecoder().decode(AITargetSwitcherSettings.self, from: data) {
            return settings
        }

        // 迁移旧的独立设置
        switch target {
        case .claude:
            let legacy = ClaudeCodeSwitcherSettings.load()
            return AITargetSwitcherSettings(
                isEnabled: legacy.isEnabled,
                alias: legacy.alias,
                hotKeyCode: legacy.hotKeyCode,
                hotKeyModifiers: legacy.hotKeyModifiers
            )
        case .codex:
            let legacy = CodexSwitcherSettings.load()
            return AITargetSwitcherSettings(
                isEnabled: legacy.isEnabled,
                alias: legacy.alias,
                hotKeyCode: legacy.hotKeyCode,
                hotKeyModifiers: legacy.hotKeyModifiers
            )
        default:
            return .default(for: target)
        }
    }

    func save(for target: AppTarget) {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey(for: target))
        }
    }
}
