import Foundation

// MARK: - Provider 分类

/// Provider 分类
enum ClaudeProviderCategory: String, Codable, CaseIterable {
    case official
    case cnOfficial = "cn_official"
    case aggregator
    case thirdParty = "third_party"
    case cloudProvider = "cloud_provider"

    var displayName: String {
        switch self {
        case .official: return "官方"
        case .cnOfficial: return "国内官方"
        case .aggregator: return "聚合平台"
        case .thirdParty: return "第三方"
        case .cloudProvider: return "云服务商"
        }
    }

    var iconName: String {
        switch self {
        case .official: return "checkmark.shield"
        case .cnOfficial: return "checkmark.shield.fill"
        case .aggregator: return "square.grid.2x2"
        case .thirdParty: return "star"
        case .cloudProvider: return "cloud"
        }
    }
}

// MARK: - Wire API

/// Provider 使用的 API 协议
enum ProviderWireAPI: String, Codable, CaseIterable, Identifiable {
    case chatCompletions = "chat_completions"
    case responses
    case anthropicMessages = "anthropic_messages"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .chatCompletions: return "OpenAI Chat Completions"
        case .responses: return "OpenAI Responses"
        case .anthropicMessages: return "Anthropic Messages"
        }
    }

    var shortName: String {
        switch self {
        case .chatCompletions: return "Chat"
        case .responses: return "Responses"
        case .anthropicMessages: return "Anthropic"
        }
    }
}

// MARK: - AI Provider

/// 通用 AI CLI Provider 数据模型
struct ClaudeProvider: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var settingsConfig: [String: String]  // 通用 key + 各 CLI 原生 env / 扩展字段
    var category: ClaudeProviderCategory
    var websiteUrl: String?
    var notes: String?
    var icon: String?
    var iconColor: String?
    var currentApps: Set<AppTarget>
    var createdAt: Date
    var sortIndex: Int
    var apps: Set<AppTarget>
    var wireAPI: ProviderWireAPI
    var extraModels: [String]

    /// 旧字段：任意 app 上处于激活态即视为 true；写入时映射回 currentApps
    var isCurrent: Bool {
        get { !currentApps.isEmpty }
        set { currentApps = newValue ? apps : [] }
    }

    init(
        id: UUID = UUID(),
        name: String,
        settingsConfig: [String: String] = [:],
        category: ClaudeProviderCategory = .thirdParty,
        websiteUrl: String? = nil,
        notes: String? = nil,
        icon: String? = nil,
        iconColor: String? = nil,
        isCurrent: Bool = false,
        createdAt: Date = Date(),
        sortIndex: Int = 0,
        apps: Set<AppTarget> = [.claude],
        wireAPI: ProviderWireAPI? = nil,
        currentApps: Set<AppTarget>? = nil,
        extraModels: [String] = []
    ) {
        self.id = id
        self.name = name
        self.settingsConfig = settingsConfig
        self.category = category
        self.websiteUrl = websiteUrl
        self.notes = notes
        self.icon = icon
        self.iconColor = iconColor
        self.createdAt = createdAt
        self.sortIndex = sortIndex
        self.apps = apps
        self.wireAPI = wireAPI ?? Self.inferredWireAPI(for: apps)
        self.currentApps = (currentApps ?? (isCurrent ? apps : [])).intersection(apps)
        self.extraModels = extraModels
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, settingsConfig, category, websiteUrl, notes
        case icon, iconColor, isCurrent, createdAt, sortIndex, apps
        case currentApps, wireAPI
        case extraModels
    }

    // 向后兼容：apps / currentApps / wireAPI 缺失时的默认值
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        settingsConfig = try container.decode([String: String].self, forKey: .settingsConfig)
        category = try container.decode(ClaudeProviderCategory.self, forKey: .category)
        websiteUrl = try container.decodeIfPresent(String.self, forKey: .websiteUrl)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        icon = try container.decodeIfPresent(String.self, forKey: .icon)
        iconColor = try container.decodeIfPresent(String.self, forKey: .iconColor)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        sortIndex = try container.decode(Int.self, forKey: .sortIndex)
        apps = (try? container.decode(Set<AppTarget>.self, forKey: .apps)) ?? [.claude]

        let legacyCurrent = try container.decodeIfPresent(Bool.self, forKey: .isCurrent) ?? false
        let decodedCurrentApps = try container.decodeIfPresent(Set<AppTarget>.self, forKey: .currentApps)
        currentApps = (decodedCurrentApps ?? (legacyCurrent ? apps : [])).intersection(apps)

        wireAPI = (try container.decodeIfPresent(ProviderWireAPI.self, forKey: .wireAPI))
            ?? Self.inferredWireAPI(for: apps)
        extraModels = (try container.decodeIfPresent([String].self, forKey: .extraModels)) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(settingsConfig, forKey: .settingsConfig)
        try container.encode(category, forKey: .category)
        try container.encodeIfPresent(websiteUrl, forKey: .websiteUrl)
        try container.encodeIfPresent(notes, forKey: .notes)
        try container.encodeIfPresent(icon, forKey: .icon)
        try container.encodeIfPresent(iconColor, forKey: .iconColor)
        try container.encode(isCurrent, forKey: .isCurrent)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(sortIndex, forKey: .sortIndex)
        try container.encode(apps, forKey: .apps)
        try container.encode(currentApps, forKey: .currentApps)
        try container.encode(wireAPI, forKey: .wireAPI)
        try container.encode(extraModels, forKey: .extraModels)
    }

    // MARK: - 归一化字段

    /// API Key
    var apiKey: String? {
        settingsConfig["API_KEY"]
            ?? settingsConfig["ANTHROPIC_AUTH_TOKEN"]
            ?? settingsConfig["ANTHROPIC_API_KEY"]
            ?? settingsConfig["CODEX_API_KEY"]
    }

    /// Base URL
    var baseUrl: String? {
        settingsConfig["BASE_URL"]
            ?? settingsConfig["ANTHROPIC_BASE_URL"]
            ?? settingsConfig["CODEX_BASE_URL"]
            ?? settingsConfig["OPENAI_BASE_URL"]
    }

    /// 主模型
    var model: String? {
        settingsConfig["MODEL"]
            ?? settingsConfig["ANTHROPIC_MODEL"]
            ?? settingsConfig["CODEX_MODEL"]
    }

    /// 主模型 + 附加模型（去重、保持顺序）
    var allModels: [String] {
        var result: [String] = []
        if let model, !model.isEmpty {
            result.append(model)
        }
        for item in extraModels {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, !result.contains(trimmed) {
                result.append(trimmed)
            }
        }
        return result
    }

    /// 上下文窗口
    var contextWindow: Int? {
        settingsConfig["CONTEXT_WINDOW"].flatMap(Int.init)
    }

    /// 最大输出 token
    var maxTokens: Int? {
        settingsConfig["MAX_TOKENS"].flatMap(Int.init)
    }

    /// 稳定的 provider ID（用于各 CLI 配置中的 key）
    var providerID: String {
        let compact = id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return "launchx-\(compact.prefix(8))"
    }

    /// 模型在配置中的 key
    var modelKey: String {
        let raw = model ?? "default"
        let slug = raw
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        return slug.isEmpty ? "default" : slug
    }

    /// Codex 的 `[model_providers.<id>]` 段名
    var codexProviderID: String {
        settingsConfig["CODEX_PROVIDER_ID"] ?? Self.slugify(name)
    }

    var codexEnvKey: String {
        settingsConfig["CODEX_ENV_KEY"] ?? "OPENAI_API_KEY"
    }

    /// 写入 Claude `settings.json` 的 env（过滤内部字段与通用字段）
    var claudeEnvConfig: [String: String] {
        var env = settingsConfig
        let internalKeys = [
            "apiFormat", "apiBaseUrl", "primaryModel", "smallFastModel",
            "openrouterCompatMode", "DISABLE_NONESSENTIAL_TRAFFIC",
        ]
        for key in internalKeys {
            env.removeValue(forKey: key)
        }
        let genericKeys = [
            "API_KEY", "BASE_URL", "MODEL", "CONTEXT_WINDOW", "MAX_TOKENS",
            "WIRE_API", "PROVIDER_ID", "ENV_KEY",
        ]
        for key in genericKeys {
            env.removeValue(forKey: key)
        }
        for key in Array(env.keys) where key.hasPrefix("CODEX_") {
            env.removeValue(forKey: key)
        }
        if let apiKey, !apiKey.isEmpty {
            env["ANTHROPIC_AUTH_TOKEN"] = apiKey
            env.removeValue(forKey: "ANTHROPIC_API_KEY")
        }
        if let baseUrl, !baseUrl.isEmpty {
            env["ANTHROPIC_BASE_URL"] = baseUrl
        }
        if let model, !model.isEmpty {
            env["ANTHROPIC_MODEL"] = model
            let smallFast = env["ANTHROPIC_SMALL_FAST_MODEL"]?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if smallFast == nil || smallFast?.isEmpty == true {
                env["ANTHROPIC_SMALL_FAST_MODEL"] = model
            }
        }
        return env
    }

    static func == (lhs: ClaudeProvider, rhs: ClaudeProvider) -> Bool {
        lhs.id == rhs.id
    }

    // MARK: - 工具

    private static func inferredWireAPI(for apps: Set<AppTarget>) -> ProviderWireAPI {
        if apps == [.claude] {
            return .anthropicMessages
        }
        if apps == [.codex] {
            return .responses
        }
        return .chatCompletions
    }

    private static func slugify(_ value: String) -> String {
        let slug = value
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "_")
        return slug.isEmpty ? "launchx" : slug
    }
}
