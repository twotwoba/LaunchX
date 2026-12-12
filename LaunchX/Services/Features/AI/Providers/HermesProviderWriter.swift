import Foundation

/// Hermes：~/.hermes/config.yaml 的 providers + model 段
struct HermesProviderWriter: ProviderConfigWriting {
    var target: AppTarget { .hermes }

    func apply(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .hermes) else {
            throw ProviderConfigError.invalidConfig(target.displayName, "找不到配置路径")
        }

        let values = ProviderConfigValues(provider)
        let baseURL = try values.requireBaseURL()
        _ = try values.requireModel()

        var editor = YamlBlockEditor(text: ConfigFileIO.readText(url) ?? "")
        let envKey = envKeyName(for: values.providerID)
        let primary = values.models.first ?? ""

        var lines = [
            "  \(values.providerID):",
            "    name: \(YamlValue.scalar(values.name))",
            "    api: \(YamlValue.scalar(baseURL))",
            "    transport: \(YamlValue.scalar(transport(for: values.wireAPI)))",
            "    default_model: \(YamlValue.scalar(primary))",
        ]

        if let key = values.apiKey, !key.isEmpty {
            try writeEnvKey(key, name: envKey)
            lines.append("    key_env: \(YamlValue.scalar(envKey))")
        }

        if !values.models.isEmpty {
            lines.append("    models:")
            for model in values.models {
                lines.append("      \(YamlValue.scalar(model)):")
                lines.append("        context_length: \(values.contextWindow)")
            }
        }

        editor.setNestedEntry(
            block: "providers",
            entry: values.providerID,
            renderedEntry: lines
        )

        // 旧版直接写在 model 下的字段清理掉，统一走命名 provider
        editor.removeTopLevelMappingKeys(
            block: "model",
            keys: ["base_url", "api_key", "api_mode", "key_env"]
        )
        editor.setTopLevelMappingKeys(block: "model", values: [
            ("provider", YamlValue.scalar("custom:\(values.providerID)")),
            ("default", YamlValue.scalar(primary)),
        ])

        try ConfigFileIO.writeText(editor.serialize(), to: url)
    }

    func remove(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .hermes),
              let text = ConfigFileIO.readText(url) else {
            return
        }
        var editor = YamlBlockEditor(text: text)
        editor.removeNestedEntry(block: "providers", entry: provider.providerID)

        let active = editor.topLevelMappingValue(block: "model", key: "provider")
        if active == "custom:\(provider.providerID)" || active == provider.providerID {
            editor.removeTopLevelMappingKeys(
                block: "model",
                keys: ["provider", "default", "base_url", "api_key", "api_mode", "key_env"]
            )
        }

        try ConfigFileIO.writeText(editor.serialize(), to: url)
        removeEnvKey(name: envKeyName(for: provider.providerID))
    }

    func currentProviderIdentifier() -> String? {
        guard let url = CLITargetPaths.providerFile(for: .hermes),
              let text = ConfigFileIO.readText(url) else {
            return nil
        }
        let editor = YamlBlockEditor(text: text)
        return editor.topLevelMappingValue(block: "model", key: "provider")
    }

    // MARK: - 读取（供 Provider 导入）

    func importedProvider() -> ClaudeProvider? {
        guard let url = CLITargetPaths.providerFile(for: .hermes),
              let text = ConfigFileIO.readText(url) else {
            return nil
        }
        let editor = YamlBlockEditor(text: text)

        let active = editor.topLevelMappingValue(block: "model", key: "provider") ?? ""
        let modelDefault = editor.topLevelMappingValue(block: "model", key: "default")

        if active.hasPrefix("custom:") {
            let name = String(active.dropFirst("custom:".count))
            let fields = editor.nestedEntryValues(block: "providers", entry: name)
            let baseURL = fields["api"] ?? fields["base_url"] ?? fields["url"]
            let model = modelDefault ?? fields["default_model"] ?? fields["model"]
            guard baseURL != nil || model != nil else { return nil }

            let key: String?
            if let keyName = fields["key_env"] {
                key = resolveEnv(name: keyName)
            } else {
                key = resolveValue(fields["api_key"])
            }
            let transportName = fields["transport"] ?? fields["api_mode"] ?? "chat_completions"
            let modelList = editor.nestedSubKeys(
                block: "providers", entry: name, subBlock: "models")
            let extras = modelList.filter { $0 != model }

            return makeProvider(
                name: fields["name"] ?? name,
                baseURL: baseURL,
                apiKey: key,
                model: model,
                extraModels: extras,
                transportName: transportName
            )
        }

        // 旧版：model.base_url / model.default / model.api_mode
        let baseURL = editor.topLevelMappingValue(block: "model", key: "base_url")
        let model = modelDefault
        guard baseURL != nil || model != nil else { return nil }
        let key = resolveValue(editor.topLevelMappingValue(block: "model", key: "api_key"))
        let transportName = editor.topLevelMappingValue(block: "model", key: "api_mode")
            ?? "chat_completions"

        return makeProvider(
            name: "Hermes 当前配置",
            baseURL: baseURL,
            apiKey: key,
            model: model,
            extraModels: [],
            transportName: transportName
        )
    }

    // MARK: - 工具

    private func makeProvider(
        name: String,
        baseURL: String?,
        apiKey: String?,
        model: String?,
        extraModels: [String],
        transportName: String
    ) -> ClaudeProvider? {
        guard baseURL != nil || model != nil else { return nil }

        let wire: ProviderWireAPI
        switch transportName {
        case "anthropic_messages": wire = .anthropicMessages
        case "codex_responses": wire = .responses
        default: wire = .chatCompletions
        }

        var config: [String: String] = [:]
        if let baseURL, !baseURL.isEmpty { config["BASE_URL"] = baseURL }
        if let apiKey, !apiKey.isEmpty { config["API_KEY"] = apiKey }
        if let model, !model.isEmpty { config["MODEL"] = model }

        return ClaudeProvider(
            name: name,
            settingsConfig: config,
            category: .thirdParty,
            notes: "从现有 Hermes 配置导入",
            apps: [.hermes],
            wireAPI: wire,
            currentApps: [],
            extraModels: extraModels
        )
    }

    private func transport(for wire: ProviderWireAPI) -> String {
        switch wire {
        case .chatCompletions: return "chat_completions"
        case .responses: return "codex_responses"
        case .anthropicMessages: return "anthropic_messages"
        }
    }

    private func envKeyName(for providerID: String) -> String {
        let suffix = providerID
            .replacingOccurrences(of: "launchx-", with: "")
            .uppercased()
            .replacingOccurrences(of: "-", with: "_")
        return "LAUNCHX_HERMES_\(suffix)"
    }

    private func writeEnvKey(_ value: String, name: String) throws {
        let url = CLITargetPaths.hermesEnvFile()
        var lines = (ConfigFileIO.readText(url) ?? "").components(separatedBy: "\n")
        let prefix = "\(name)="
        lines.removeAll { $0.hasPrefix(prefix) }
        if lines.last?.isEmpty == false {
            lines.append("")
        }
        lines.append("\(prefix)\(value)")
        try ConfigFileIO.writeText(lines.joined(separator: "\n"), to: url)
    }

    private func removeEnvKey(name: String) {
        let url = CLITargetPaths.hermesEnvFile()
        guard let text = ConfigFileIO.readText(url) else { return }
        let prefix = "\(name)="
        let lines = text.components(separatedBy: "\n").filter { !$0.hasPrefix(prefix) }
        try? ConfigFileIO.writeText(lines.joined(separator: "\n"), to: url)
    }

    private func resolveValue(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.hasPrefix("${"), raw.hasSuffix("}") {
            return resolveEnv(name: String(raw.dropFirst(2).dropLast()))
        }
        return raw
    }

    private func resolveEnv(name: String) -> String? {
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
}
