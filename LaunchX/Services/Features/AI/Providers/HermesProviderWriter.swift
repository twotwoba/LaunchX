import Foundation

/// Hermes：~/.hermes/config.yaml 的 model 段 + ~/.hermes/.env
struct HermesProviderWriter: ProviderConfigWriting {
    var target: AppTarget { .hermes }

    private static let envKey = "LAUNCHX_HERMES_API_KEY"

    func apply(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .hermes) else {
            throw ProviderConfigError.invalidConfig(target.displayName, "找不到配置路径")
        }

        let values = ProviderConfigValues(provider)
        let baseURL = try values.requireBaseURL()
        let model = try values.requireModel()

        let text = ConfigFileIO.readText(url) ?? ""
        var editor = YamlBlockEditor(text: text)

        var pairs: [(String, String)] = [
            ("provider", YamlValue.scalar("custom")),
            ("default", YamlValue.scalar(model)),
            ("base_url", YamlValue.scalar(baseURL)),
            ("api_mode", YamlValue.scalar(apiMode(for: values.wireAPI))),
        ]

        if let key = values.apiKey, !key.isEmpty {
            try writeEnvKey(key)
            pairs.append(("api_key", YamlValue.scalar("${\(Self.envKey)}")))
        } else {
            editor.removeTopLevelMappingKeys(block: "model", keys: ["api_key"])
            removeEnvKey()
        }

        editor.setTopLevelMappingKeys(block: "model", values: pairs)
        try ConfigFileIO.writeText(editor.serialize(), to: url)
    }

    func remove(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .hermes),
              let text = ConfigFileIO.readText(url) else {
            return
        }
        var editor = YamlBlockEditor(text: text)
        let liveBase = editor.topLevelMappingValue(block: "model", key: "base_url")
        guard liveBase == provider.baseUrl else { return }

        editor.removeTopLevelMappingKeys(
            block: "model",
            keys: ["provider", "default", "base_url", "api_key", "api_mode"]
        )
        try ConfigFileIO.writeText(editor.serialize(), to: url)
        removeEnvKey()
    }

    func currentProviderIdentifier() -> String? {
        guard let url = CLITargetPaths.providerFile(for: .hermes),
              let text = ConfigFileIO.readText(url) else {
            return nil
        }
        return YamlBlockEditor(text: text).topLevelMappingValue(block: "model", key: "base_url")
    }

    // MARK: - 工具

    private func apiMode(for wire: ProviderWireAPI) -> String {
        switch wire {
        case .chatCompletions: return "chat_completions"
        case .responses: return "codex_responses"
        case .anthropicMessages: return "anthropic_messages"
        }
    }

    private func writeEnvKey(_ value: String) throws {
        let url = CLITargetPaths.hermesEnvFile()
        var lines = (ConfigFileIO.readText(url) ?? "").components(separatedBy: "\n")
        let prefix = "\(Self.envKey)="
        lines.removeAll { $0.hasPrefix(prefix) }
        if lines.last?.isEmpty == false {
            lines.append("")
        }
        lines.append("\(prefix)\(value)")
        try ConfigFileIO.writeText(lines.joined(separator: "\n"), to: url)
    }

    private func removeEnvKey() {
        let url = CLITargetPaths.hermesEnvFile()
        guard let text = ConfigFileIO.readText(url) else { return }
        let prefix = "\(Self.envKey)="
        let lines = text.components(separatedBy: "\n").filter { !$0.hasPrefix(prefix) }
        try? ConfigFileIO.writeText(lines.joined(separator: "\n"), to: url)
    }
}
