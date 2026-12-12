import Foundation

/// OpenCode：~/.config/opencode/opencode.json(c)
struct OpenCodeProviderWriter: ProviderConfigWriting {
    var target: AppTarget { .opencode }

    func apply(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .opencode) else {
            throw ProviderConfigError.invalidConfig(target.displayName, "找不到配置路径")
        }

        let values = ProviderConfigValues(provider)
        let baseURL = try values.requireBaseURL()
        _ = try values.requireModel()

        var root = try OpenCodeConfigFile.read(url)
        if root["providers"] == nil, root["provider"] != nil {
            throw ProviderConfigError.unsupportedConfigVersion(
                "检测到 OpenCode v1 的 `provider` 配置。请先升级 OpenCode 或手动迁移到 v2 的 `providers` 结构。"
            )
        }

        var providers = root["providers"] as? [String: Any] ?? [:]

        var entry: [String: Any] = [
            "name": provider.name,
            "package": packageName(for: values.wireAPI),
        ]
        var settings: [String: Any] = ["baseURL": baseURL]
        if let key = values.apiKey, !key.isEmpty {
            let keyURL = CLITargetPaths.openCodeKeyFile(for: values.providerID)
            try ConfigFileIO.writeText(key, to: keyURL)
            settings["apiKey"] = "{file:\(keyURL.path)}"
        }
        entry["settings"] = settings
        var modelEntries: [String: Any] = [:]
        for (index, modelID) in values.models.enumerated() {
            let key = index == 0 ? provider.modelKey : "\(provider.modelKey)-\(index + 1)"
            modelEntries[key] = [
                "modelID": modelID,
                "name": modelID,
            ]
        }
        entry["models"] = modelEntries
        providers[values.providerID] = entry
        root["providers"] = providers

        if provider.currentApps.contains(.opencode) {
            root["model"] = "\(values.providerID)/\(provider.modelKey)"
        }

        try OpenCodeConfigFile.write(root, to: url)
    }

    func remove(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .opencode) else { return }
        var root = try OpenCodeConfigFile.read(url)
        guard var providers = root["providers"] as? [String: Any] else { return }
        guard providers[provider.providerID] != nil else { return }

        providers.removeValue(forKey: provider.providerID)
        root["providers"] = providers

        if let model = root["model"] as? String,
           model.hasPrefix("\(provider.providerID)/") {
            root.removeValue(forKey: "model")
        }

        try OpenCodeConfigFile.write(root, to: url)
        try? FileManager.default.removeItem(
            at: CLITargetPaths.openCodeKeyFile(for: provider.providerID)
        )
    }

    func currentProviderIdentifier() -> String? {
        guard let url = CLITargetPaths.providerFile(for: .opencode),
              let root = try? OpenCodeConfigFile.read(url),
              let model = root["model"] as? String else {
            return nil
        }
        return model.components(separatedBy: "/").first
    }

    // MARK: - 工具

    private func packageName(for wire: ProviderWireAPI) -> String {
        switch wire {
        case .chatCompletions:
            return "@opencode/ai/providers/openai-compatible"
        case .responses:
            return "@opencode/ai/providers/openai-compatible/responses"
        case .anthropicMessages:
            return "@opencode/ai/providers/anthropic-compatible"
        }
    }
}
