import Foundation

/// 配置同步的目标应用
enum AppTarget: String, Codable, CaseIterable, Hashable {
    case claude
    case codex
    case opencode
    case grok
    case hermes
    case pi

    var displayName: String {
        switch self {
        case .claude: return "Claude Code"
        case .codex: return "Codex"
        case .opencode: return "OpenCode"
        case .grok: return "Grok Build"
        case .hermes: return "Hermes"
        case .pi: return "Pi"
        }
    }

    var iconName: String {
        switch self {
        case .claude: return "bubble.left.and.bubble.right"
        case .codex: return "terminal"
        case .opencode: return "chevron.left.forwardslash.chevron.right"
        case .grok: return "bolt.fill"
        case .hermes: return "brain.head.profile"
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
        case .hermes: return "HermesLogo"
        case .pi: return "PiLogo"
        }
    }

    /// 配置格式的展示名称
    var configFormatName: String {
        switch self {
        case .claude, .opencode, .pi: return "JSON"
        case .codex, .grok: return "TOML"
        case .hermes: return "YAML"
        }
    }

    /// 是否支持自定义 Provider
    var supportsCustomProvider: Bool {
        switch self {
        case .claude, .codex, .opencode, .grok, .hermes, .pi: return true
        }
    }

    /// 是否支持全局上下文提示词
    var supportsContextPrompt: Bool {
        switch self {
        case .hermes: return false
        default: return true
        }
    }

    /// 该 CLI 支持的 wire API
    var wireAPIs: [ProviderWireAPI] {
        switch self {
        case .claude: return [.anthropicMessages]
        case .codex: return [.responses]
        case .opencode, .grok, .hermes, .pi:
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
        case .hermes: return "hm"
        case .pi: return "pi"
        }
    }
}

extension AppTarget {
    /// 是否为共享 `~/.agents/skills` 的 target
    var usesSharedAgentsSkillsDir: Bool {
        switch self {
        case .codex, .opencode, .pi: return true
        default: return false
        }
    }
}
