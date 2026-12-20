import Foundation

/// 配置同步的目标应用
enum AppTarget: String, Codable, CaseIterable, Hashable {
    case claude
    case codex
    case opencode
    case grok
    case pi

    var displayName: String {
        switch self {
        case .claude: return "Claude Code"
        case .codex: return "Codex"
        case .opencode: return "OpenCode"
        case .grok: return "Grok Build"
        case .pi: return "Pi"
        }
    }

    var iconName: String {
        switch self {
        case .claude: return "bubble.left.and.bubble.right"
        case .codex: return "terminal"
        case .opencode: return "chevron.left.forwardslash.chevron.right"
        case .grok: return "bolt.fill"
        case .pi: return "function"
        }
    }

    /// 品牌 logo 资源名（若有）
    var iconImageName: String? {
        switch self {
        case .claude: return "ClaudeLogo"
        case .codex: return "OpenAILogo"
        case .opencode: return "OpenCodeLogo"
        case .grok: return "GrokLogo"
        case .pi: return "PiLogo"
        }
    }

    /// 配置格式的展示名称
    var configFormatName: String {
        switch self {
        case .claude, .opencode, .pi: return "JSON"
        case .codex, .grok: return "TOML"
        }
    }

    /// 是否支持自定义 Provider
    var supportsCustomProvider: Bool {
        switch self {
        case .claude, .codex, .opencode, .grok, .pi: return true
        }
    }

    /// 是否支持全局上下文提示词
    var supportsContextPrompt: Bool { true }

    /// 该 CLI 支持的 wire API
    var wireAPIs: [ProviderWireAPI] {
        switch self {
        case .claude: return [.anthropicMessages]
        case .codex: return [.responses]
        case .opencode, .grok, .pi:
            return [.chatCompletions, .responses, .anthropicMessages]
        }
    }

    /// 搜索面板 / 设置的默认别名
    var defaultAlias: String {
        switch self {
        case .claude: return "cc"
        case .codex: return "cx"
        case .opencode: return "oc"
        case .grok: return "gk"
        case .pi: return "pi"
        }
    }
}

extension AppTarget {
    /// 解码时丢弃已下线的 target（如旧数据里的 hermes），避免整组失败后把其他应用一并清掉。
    static func decodeSet<K: CodingKey>(
        from container: KeyedDecodingContainer<K>,
        forKey key: K,
        default defaultValue: Set<AppTarget>
    ) -> Set<AppTarget> {
        guard container.contains(key) else { return defaultValue }
        if let raw = try? container.decode([String].self, forKey: key) {
            return Set(raw.compactMap(AppTarget.init(rawValue:)))
        }
        return (try? container.decode(Set<AppTarget>.self, forKey: key)) ?? defaultValue
    }

    static func decodeSetIfPresent<K: CodingKey>(
        from container: KeyedDecodingContainer<K>,
        forKey key: K
    ) -> Set<AppTarget>? {
        guard container.contains(key), (try? container.decodeNil(forKey: key)) != true else {
            return nil
        }
        if let raw = try? container.decode([String].self, forKey: key) {
            return Set(raw.compactMap(AppTarget.init(rawValue:)))
        }
        return try? container.decode(Set<AppTarget>.self, forKey: key)
    }

    /// 是否为共享 `~/.agents/skills` 的 target
    var usesSharedAgentsSkillsDir: Bool {
        switch self {
        case .codex, .opencode, .pi: return true
        default: return false
        }
    }
}
