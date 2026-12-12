import Foundation
import Combine

/// Provider 切换错误
enum ProviderSwitchError: LocalizedError {
    case providerNotFound
    case settingsWriteFailed(Error)
    case persistFailed(Error)
    case targetWriteFailed(AppTarget, Error)

    var errorDescription: String? {
        switch self {
        case .providerNotFound:
            return "未找到目标 Provider"
        case .settingsWriteFailed(let error):
            return "写入配置失败：\(error.localizedDescription)"
        case .persistFailed(let error):
            return "保存数据失败：\(error.localizedDescription)"
        case .targetWriteFailed(let target, let error):
            return "写入 \(target.displayName) 配置失败：\(error.localizedDescription)"
        }
    }
}

/// 通用 AI CLI Provider 管理服务
@MainActor
final class ClaudeProviderService: ObservableObject {
    static let shared = ClaudeProviderService()

    @Published var providers: [ClaudeProvider] = []

    /// 指定 CLI 当前激活的 Provider
    func currentProvider(for target: AppTarget) -> ClaudeProvider? {
        providers.first { $0.currentApps.contains(target) && $0.apps.contains(target) }
    }

    /// 当前激活的 Claude Code Provider
    var currentClaudeProvider: ClaudeProvider? {
        currentProvider(for: .claude)
    }

    /// 当前激活的 Codex Provider
    var currentCodexProvider: ClaudeProvider? {
        currentProvider(for: .codex)
    }

    /// 向后兼容：返回最近一个处于激活态的 provider
    var currentProvider: ClaudeProvider? {
        providers.first { !$0.currentApps.isEmpty }
    }

    private let store = ClaudeDataStore.shared
    private let fileManager = FileManager.default

    private init() {
        loadData()
    }

    // MARK: - 数据加载

    private func loadData() {
        providers = store.loadProviders()
    }

    private func persistData() throws {
        try store.saveProviders(providers)
    }

    // MARK: - Claude Code 配置文件路径

    private var claudeSettingsPath: URL {
        fileManager.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }

    // MARK: - CRUD

    /// 添加 Provider
    func addProvider(_ provider: ClaudeProvider) throws {
        var newProvider = provider
        newProvider.sortIndex = providers.count
        newProvider.currentApps = newProvider.currentApps.intersection(newProvider.apps)

        // 如果某个 app 还没有激活的 provider，自动设为 current
        for app in newProvider.apps where !providers.contains(where: { $0.currentApps.contains(app) }) {
            newProvider.currentApps.insert(app)
        }

        providers.append(newProvider)

        // 首个 Provider 自动激活时，立即写入对应 CLI 配置
        do {
            for target in newProvider.currentApps {
                if let writer = ProviderWriterFactory.writer(for: target) {
                    try writer.apply(newProvider)
                }
            }
            try persistData()
        } catch {
            providers.removeAll { $0.id == newProvider.id }
            throw error
        }
    }

    /// 从预设添加 Provider
    func addProvider(
        from preset: ClaudeProviderPreset,
        apiKey: String,
        apps: Set<AppTarget> = [.claude],
        wireAPI: ProviderWireAPI? = nil
    ) throws {
        let provider = preset.createProvider(
            apiKey: apiKey,
            apps: apps,
            wireAPI: wireAPI ?? (apps == [.claude] ? .anthropicMessages : .chatCompletions)
        )
        try addProvider(provider)
    }

    /// 更新 Provider
    func updateProvider(_ provider: ClaudeProvider) throws {
        guard let index = providers.firstIndex(where: { $0.id == provider.id }) else { return }
        let old = providers[index]

        var updated = provider
        updated.currentApps = updated.currentApps.intersection(updated.apps)
        providers[index] = updated

        do {
            // 对仍处于激活态的 target 重写配置
            for target in updated.currentApps {
                if let writer = ProviderWriterFactory.writer(for: target) {
                    try writer.apply(updated)
                }
            }

            // 从 apps 中移除但仍处于激活态的 target：撤销该 target 的配置
            let removedApps = old.currentApps.subtracting(updated.currentApps)
            for target in removedApps {
                if let writer = ProviderWriterFactory.writer(for: target) {
                    try? writer.remove(old)
                }
            }

            try persistData()
        } catch {
            providers[index] = old
            throw error
        }
    }

    /// 删除 Provider
    func deleteProvider(_ provider: ClaudeProvider) throws -> Bool {
        guard provider.currentApps.isEmpty else { return false }

        for target in provider.apps {
            if let writer = ProviderWriterFactory.writer(for: target) {
                try? writer.remove(provider)
            }
        }

        providers.removeAll { $0.id == provider.id }
        try persistData()
        return true
    }

    /// 获取所有 Provider
    func getAllProviders() -> [ClaudeProvider] {
        providers
    }

    // MARK: - 切换 Provider

    /// 切换到指定 Provider。
    /// - Parameter target: 只切换该 CLI；nil 表示切换该 Provider 适用的全部 CLI。
    func switchProvider(to targetProvider: ClaudeProvider, for target: AppTarget? = nil) throws {
        let affectedApps: Set<AppTarget>
        if let target {
            guard targetProvider.apps.contains(target) else {
                throw ProviderSwitchError.providerNotFound
            }
            affectedApps = [target]
        } else {
            affectedApps = targetProvider.apps
        }

        let alreadyActive = targetProvider.currentApps.isSuperset(of: affectedApps)
        guard !alreadyActive else { return }

        // 1. 保存旧数据（用于回滚）
        let snapshot = providers

        // 2. Backfill: 读取当前 Claude settings.json 回填到旧 Provider
        backfillCurrentProvider()

        // 3. 备份当前 Claude 配置
        try store.backupClaudeSettings()

        // 4. 更新 currentApps（仅影响涉及的 app target）
        for i in providers.indices {
            let shared = providers[i].apps.intersection(affectedApps)
            if !shared.isEmpty {
                providers[i].currentApps.subtract(affectedApps)
            }
        }
        if let index = providers.firstIndex(where: { $0.id == targetProvider.id }) {
            providers[index].currentApps.formUnion(affectedApps)
        }

        guard let activatedProvider = providers.first(where: { $0.id == targetProvider.id }) else {
            providers = snapshot
            throw ProviderSwitchError.providerNotFound
        }

        // 5. 写入新配置
        do {
            for app in affectedApps {
                guard let writer = ProviderWriterFactory.writer(for: app) else { continue }
                try writer.apply(activatedProvider)
            }
        } catch {
            providers = snapshot
            throw ProviderSwitchError.settingsWriteFailed(error)
        }

        // 6. 持久化
        do {
            try store.saveProviders(providers)
        } catch {
            throw ProviderSwitchError.persistFailed(error)
        }

        // 7. 触发 MCP / Skills 同步
        Task { @MainActor in
            try? ClaudeMcpService.shared.syncAll()
        }
        Task { @MainActor in
            ClaudeSkillService.shared.syncAllEnabled()
        }
    }

    // MARK: - 配置读写（兼容旧调用）

    /// 读取 ~/.claude/settings.json
    func readClaudeSettings() -> [String: Any]? {
        guard let url = CLITargetPaths.providerFile(for: .claude),
              fileManager.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return json
    }

    /// 原子写入 ~/.claude/settings.json
    func writeClaudeSettings(_ provider: ClaudeProvider) throws {
        try ClaudeProviderWriter().apply(provider)
    }

    /// 将 Provider 配置写入 Codex 的 config.toml
    func writeCodexSettings(_ provider: ClaudeProvider) throws {
        try CodexProviderWriter().apply(provider)
    }

    /// 从已有 Codex 配置导入 Provider
    func importDefaultCodexConfig() -> ClaudeProvider? {
        let doc = store.readCodexConfig()
        let auth = store.readCodexAuth()

        guard doc != nil || auth != nil else { return nil }

        let model = doc?.getString("model")
        let modelProvider = doc?.getString("model_provider")

        var providerName: String? = modelProvider
        var baseUrl: String?
        var envKey: String?

        if let doc = doc {
            let providerSections = doc.sectionsWithPrefix("model_providers.")
            if let mp = modelProvider {
                let targetSection = "model_providers.\(mp)"
                providerName = doc.getString("name", in: targetSection) ?? mp
                baseUrl = doc.getString("base_url", in: targetSection)
                envKey = doc.getString("env_key", in: targetSection)
            } else if let section = providerSections.first {
                let sectionId = section.replacingOccurrences(of: "model_providers.", with: "")
                providerName = doc.getString("name", in: section) ?? sectionId
                baseUrl = doc.getString("base_url", in: section)
                envKey = doc.getString("env_key", in: section)
            }
        }

        let resolvedEnvKey = envKey ?? "OPENAI_API_KEY"
        let apiKey = auth?[resolvedEnvKey] ?? auth?["OPENAI_API_KEY"]

        guard apiKey != nil || baseUrl != nil || model != nil else { return nil }

        var settingsConfig: [String: String] = [:]
        if let apiKey { settingsConfig["CODEX_API_KEY"] = apiKey }
        if let baseUrl { settingsConfig["CODEX_BASE_URL"] = baseUrl }
        if let model { settingsConfig["CODEX_MODEL"] = model }
        if let envKey { settingsConfig["CODEX_ENV_KEY"] = envKey }
        if let modelProvider { settingsConfig["CODEX_PROVIDER_ID"] = modelProvider }

        let defaultProvider = ClaudeProvider(
            name: providerName ?? "Codex 默认配置",
            settingsConfig: settingsConfig,
            category: .thirdParty,
            notes: "从现有 Codex 配置导入",
            isCurrent: false,
            apps: [.codex],
            wireAPI: .responses
        )
        providers.append(defaultProvider)
        try? persistData()
        return defaultProvider
    }

    // MARK: - 从新 CLI 配置导入

    /// 从 OpenCode / Grok / Hermes / Pi 的现有配置导入 Provider
    func importDefaultProvider(for target: AppTarget) -> ClaudeProvider? {
        guard target != .claude, target != .codex else { return nil }
        guard !providers.contains(where: { $0.apps.contains(target) }) else { return nil }

        let imported: ClaudeProvider?
        switch target {
        case .opencode: imported = importOpenCodeProvider()
        case .grok: imported = importGrokProvider()
        case .hermes: imported = importHermesProvider()
        case .pi: imported = importPiProvider()
        default: imported = nil
        }

        guard let imported else { return nil }
        providers.append(imported)
        try? persistData()
        return imported
    }

    private func makeImportedProvider(
        name: String,
        baseURL: String?,
        apiKey: String?,
        model: String?,
        wireAPI: ProviderWireAPI,
        target: AppTarget
    ) -> ClaudeProvider? {
        guard baseURL != nil || model != nil else { return nil }
        var config: [String: String] = [:]
        if let baseURL, !baseURL.isEmpty { config["BASE_URL"] = baseURL }
        if let apiKey, !apiKey.isEmpty { config["API_KEY"] = apiKey }
        if let model, !model.isEmpty { config["MODEL"] = model }
        return ClaudeProvider(
            name: name,
            settingsConfig: config,
            category: .thirdParty,
            notes: "从现有 \(target.displayName) 配置导入",
            apps: [target],
            wireAPI: wireAPI,
            currentApps: []
        )
    }

    private func importOpenCodeProvider() -> ClaudeProvider? {
        guard let url = CLITargetPaths.providerFile(for: .opencode),
              let root = try? OpenCodeConfigFile.read(url),
              let providersDict = root["providers"] as? [String: Any],
              !providersDict.isEmpty else {
            return nil
        }

        let modelRef = root["model"] as? String
        let providerKey = modelRef?.components(separatedBy: "/").first
        let entry = (providerKey.flatMap { providersDict[$0] as? [String: Any] })
            ?? (providersDict.first?.value as? [String: Any])
        guard let entry else { return nil }

        let settings = entry["settings"] as? [String: Any]
        let baseURL = settings?["baseURL"] as? String
        let apiKey = resolveOpenCodeKey(settings?["apiKey"] as? String)

        var model: String?
        if let models = entry["models"] as? [String: Any],
           let first = models.values.first as? [String: Any] {
            model = first["modelID"] as? String
        }

        let package = entry["package"] as? String ?? ""
        let wire: ProviderWireAPI
        if package.contains("anthropic") {
            wire = .anthropicMessages
        } else if package.contains("responses") {
            wire = .responses
        } else {
            wire = .chatCompletions
        }

        let name = entry["name"] as? String ?? providerKey ?? "OpenCode 当前配置"
        return makeImportedProvider(
            name: name, baseURL: baseURL, apiKey: apiKey, model: model,
            wireAPI: wire, target: .opencode)
    }

    private func importGrokProvider() -> ClaudeProvider? {
        guard let url = CLITargetPaths.providerFile(for: .grok),
              let text = ConfigFileIO.readText(url) else {
            return nil
        }
        let doc = TomlDocument(content: text)
        let sections = doc.sectionsWithPrefix("model.")
        guard !sections.isEmpty else { return nil }

        let defaultKey = doc.getString("default", in: "models")
        let chosen = sections.first { section in
            let raw = section.replacingOccurrences(of: "model.", with: "")
            let unquoted = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            return unquoted == defaultKey
        } ?? sections[0]

        let baseURL = doc.getString("base_url", in: chosen)
        let model = doc.getString("model", in: chosen)
        let apiKey = doc.getString("api_key", in: chosen)
        let name = doc.getString("name", in: chosen)
            ?? chosen.replacingOccurrences(of: "model.", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        let backend = doc.getString("api_backend", in: chosen) ?? "chat_completions"
        let wire: ProviderWireAPI
        switch backend {
        case "messages": wire = .anthropicMessages
        case "responses": wire = .responses
        default: wire = .chatCompletions
        }

        return makeImportedProvider(
            name: name, baseURL: baseURL, apiKey: apiKey, model: model,
            wireAPI: wire, target: .grok)
    }

    private func importHermesProvider() -> ClaudeProvider? {
        guard let url = CLITargetPaths.providerFile(for: .hermes),
              let text = ConfigFileIO.readText(url) else {
            return nil
        }
        let editor = YamlBlockEditor(text: text)
        let baseURL = editor.topLevelMappingValue(block: "model", key: "base_url")
        let model = editor.topLevelMappingValue(block: "model", key: "default")
        guard baseURL != nil || model != nil else { return nil }

        let apiKey = resolveHermesKey(editor.topLevelMappingValue(block: "model", key: "api_key"))
        let apiMode = editor.topLevelMappingValue(block: "model", key: "api_mode") ?? "chat_completions"
        let wire: ProviderWireAPI
        switch apiMode {
        case "anthropic_messages": wire = .anthropicMessages
        case "codex_responses": wire = .responses
        default: wire = .chatCompletions
        }

        return makeImportedProvider(
            name: "Hermes 当前配置", baseURL: baseURL, apiKey: apiKey, model: model,
            wireAPI: wire, target: .hermes)
    }

    private func importPiProvider() -> ClaudeProvider? {
        guard let modelsURL = CLITargetPaths.providerFile(for: .pi),
              let root = ConfigFileIO.readJSONObject(modelsURL),
              let providersDict = root["providers"] as? [String: Any],
              !providersDict.isEmpty else {
            return nil
        }
        let settings = ConfigFileIO.readJSONObject(CLITargetPaths.piSettingsFile()) ?? [:]

        let providerKey = settings["defaultProvider"] as? String
        let entry = (providerKey.flatMap { providersDict[$0] as? [String: Any] })
            ?? (providersDict.first?.value as? [String: Any])
        guard let entry else { return nil }

        let baseURL = entry["baseUrl"] as? String
        let apiKey = entry["apiKey"] as? String
        var model: String?
        if let models = entry["models"] as? [[String: Any]] {
            model = models.first?["id"] as? String
        }
        let api = entry["api"] as? String ?? "openai-completions"
        let wire: ProviderWireAPI
        if api.contains("anthropic") {
            wire = .anthropicMessages
        } else if api.contains("responses") {
            wire = .responses
        } else {
            wire = .chatCompletions
        }

        return makeImportedProvider(
            name: entry["name"] as? String ?? providerKey ?? "Pi 当前配置",
            baseURL: baseURL, apiKey: apiKey, model: model,
            wireAPI: wire, target: .pi)
    }

    private func resolveOpenCodeKey(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.hasPrefix("{file:"), raw.hasSuffix("}") {
            var path = String(raw.dropFirst(6).dropLast())
            if path.hasPrefix("~/") {
                path = fileManager.homeDirectoryForCurrentUser
                    .appendingPathComponent(String(path.dropFirst(2))).path
            }
            return try? String(contentsOfFile: path, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if raw.hasPrefix("{env:"), raw.hasSuffix("}") {
            let name = String(raw.dropFirst(5).dropLast())
            return ProcessInfo.processInfo.environment[name]
        }
        return raw
    }

    private func resolveHermesKey(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.hasPrefix("${"), raw.hasSuffix("}") {
            let name = String(raw.dropFirst(2).dropLast())
            if let value = ProcessInfo.processInfo.environment[name] {
                return value
            }
            guard let env = ConfigFileIO.readText(CLITargetPaths.hermesEnvFile()) else {
                return nil
            }
            for line in env.components(separatedBy: "\n") where line.hasPrefix("\(name)=") {
                return String(line.dropFirst(name.count + 1))
            }
            return nil
        }
        return raw
    }

    // MARK: - Backfill

    /// 回填当前 settings.json 配置到当前激活的 Claude Provider
    func backfillCurrentProvider() {
        guard let liveSettings = readClaudeSettings(),
              let liveEnv = liveSettings["env"] as? [String: Any] else {
            return
        }

        let stringEnv = liveEnv.compactMapValues { value -> String? in
            if let str = value as? String { return str }
            if let num = value as? NSNumber { return num.stringValue }
            return nil
        }

        for i in providers.indices {
            if providers[i].currentApps.contains(.claude), providers[i].apps.contains(.claude) {
                providers[i].settingsConfig = stringEnv
                break
            }
        }
    }

    // MARK: - 首次导入

    /// 导入已有的 Claude Code 配置为默认 Provider
    func importDefaultConfig() -> ClaudeProvider? {
        guard let liveSettings = readClaudeSettings(),
              let liveEnv = liveSettings["env"] as? [String: Any] else {
            return nil
        }

        if !providers.isEmpty { return nil }

        let stringEnv = liveEnv.compactMapValues { value -> String? in
            if let str = value as? String { return str }
            if let num = value as? NSNumber { return num.stringValue }
            return nil
        }

        let hasApiKey = stringEnv["ANTHROPIC_AUTH_TOKEN"] != nil || stringEnv["ANTHROPIC_API_KEY"] != nil
        let hasBaseUrl = stringEnv["ANTHROPIC_BASE_URL"] != nil

        guard hasApiKey || hasBaseUrl else { return nil }

        let defaultProvider = ClaudeProvider(
            name: "默认配置",
            settingsConfig: stringEnv,
            category: .official,
            notes: "从现有 Claude Code 配置导入",
            isCurrent: true,
            wireAPI: .anthropicMessages
        )
        providers.append(defaultProvider)
        try? persistData()
        return defaultProvider
    }

    // MARK: - 备份管理

    func listBackups() -> [URL] {
        store.listBackups()
    }

    func restoreFromBackup(_ backupURL: URL) throws {
        guard let data = try? Data(contentsOf: backupURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        guard let claudeURL = CLITargetPaths.providerFile(for: .claude) else { return }
        try JSONSerialization.data(withJSONObject: json, options: .prettyPrinted)
            .write(to: claudeURL, options: .atomic)

        backfillCurrentProvider()
        try? persistData()
    }
}
