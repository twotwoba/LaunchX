import Foundation

/// Pi：~/.pi/agent/models.json + settings.json
struct PiProviderWriter: ProviderConfigWriting {
    var target: AppTarget { .pi }

    func apply(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .pi) else {
            throw ProviderConfigError.invalidConfig(target.displayName, "找不到配置路径")
        }

        let values = ProviderConfigValues(provider)
        let baseURL = try values.requireBaseURL()
        let model = try values.requireModel()

        var root = ConfigFileIO.readJSONObject(url) ?? [:]
        var providers = root["providers"] as? [String: Any] ?? [:]

        let modelEntries: [[String: Any]] = values.models.map { modelID in
            [
                "id": modelID,
                "name": modelID,
                "reasoning": false,
                "input": ["text"],
                "cost": [
                    "input": 0,
                    "output": 0,
                    "cacheRead": 0,
                    "cacheWrite": 0,
                ],
                "contextWindow": values.contextWindow,
                "maxTokens": values.maxTokens,
            ]
        }

        var entry: [String: Any] = [
            "name": provider.name,
            "baseUrl": baseURL,
            "api": apiName(for: values.wireAPI),
            "models": modelEntries,
        ]
        if let key = values.apiKey, !key.isEmpty {
            entry["apiKey"] = key
        }
        providers[values.providerID] = entry
        root["providers"] = providers
        try ConfigFileIO.writeJSONObject(root, to: url)

        if provider.currentApps.contains(.pi) {
            try updateDefault(providerID: values.providerID, model: model)
        }
    }

    func remove(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .pi) else { return }
        var root = ConfigFileIO.readJSONObject(url) ?? [:]
        guard var providers = root["providers"] as? [String: Any] else { return }
        guard providers[provider.providerID] != nil else { return }

        providers.removeValue(forKey: provider.providerID)
        root["providers"] = providers
        try ConfigFileIO.writeJSONObject(root, to: url)

        let settingsURL = CLITargetPaths.piSettingsFile()
        if var settings = ConfigFileIO.readJSONObject(settingsURL),
           settings["defaultProvider"] as? String == provider.providerID {
            settings.removeValue(forKey: "defaultProvider")
            settings.removeValue(forKey: "defaultModel")
            try? ConfigFileIO.writeJSONObject(settings, to: settingsURL)
        }
    }

    func currentProviderIdentifier() -> String? {
        guard let settings = ConfigFileIO.readJSONObject(CLITargetPaths.piSettingsFile()) else {
            return nil
        }
        return settings["defaultProvider"] as? String
    }

    // MARK: - 工具

    private func apiName(for wire: ProviderWireAPI) -> String {
        switch wire {
        case .chatCompletions: return "openai-completions"
        case .responses: return "openai-responses"
        case .anthropicMessages: return "anthropic-messages"
        }
    }

    private func updateDefault(providerID: String, model: String) throws {
        let url = CLITargetPaths.piSettingsFile()
        var settings = ConfigFileIO.readJSONObject(url) ?? [:]
        settings["defaultProvider"] = providerID
        settings["defaultModel"] = model
        try ConfigFileIO.writeJSONObject(settings, to: url)
    }
}
