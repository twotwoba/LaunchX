import Foundation

/// Grok Build：~/.grok/config.toml 的 [model.*] / [models] 段
struct GrokProviderWriter: ProviderConfigWriting {
    var target: AppTarget { .grok }

    func apply(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .grok) else {
            throw ProviderConfigError.invalidConfig(target.displayName, "找不到配置路径")
        }

        let values = ProviderConfigValues(provider)
        let baseURL = try values.requireBaseURL()
        _ = try values.requireModel()

        var doc: TomlDocument
        if let text = ConfigFileIO.readText(url) {
            doc = TomlDocument(content: text)
        } else {
            doc = TomlDocument()
        }

        // 只清理本 Provider 托管的 model 段，保留其他 LaunchX Provider
        for section in doc.sectionsWithPrefix("model.") {
            let key = sectionKey(section)
            if key == values.providerID || key.hasPrefix(values.providerID + "-") {
                doc.removeSection(section)
            }
        }

        for (index, modelID) in values.models.enumerated() {
            let key = index == 0 ? values.providerID : "\(values.providerID)-\(index + 1)"
            let section = "model.\"\(key)\""
            doc.set("name", value: index == 0 ? provider.name : modelID, in: section)
            doc.set("model", value: modelID, in: section)
            doc.set("base_url", value: baseURL, in: section)
            doc.set("api_backend", value: backendName(for: values.wireAPI), in: section)
            doc.setRaw("context_window", value: String(values.contextWindow), in: section)

            if let apiKey = values.apiKey, !apiKey.isEmpty {
                if values.wireAPI == .anthropicMessages {
                    let headers = "{ \"x-api-key\" = \(apiKey.tomlQuoted), \"anthropic-version\" = \"2023-06-01\" }"
                    doc.setRaw("extra_headers", value: headers, in: section)
                } else {
                    doc.set("api_key", value: apiKey, in: section)
                }
            }
        }

        if provider.currentApps.contains(.grok) {
            doc.set("default", value: values.providerID, in: "models")
        }

        try ConfigFileIO.writeText(doc.serialize(), to: url)
    }

    func remove(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .grok),
              let text = ConfigFileIO.readText(url) else {
            return
        }
        var doc = TomlDocument(content: text)

        var removed = false
        for section in doc.sectionsWithPrefix("model.") {
            let key = sectionKey(section)
            if key == provider.providerID || key.hasPrefix(provider.providerID + "-") {
                doc.removeSection(section)
                removed = true
            }
        }
        guard removed else { return }

        if let current = doc.getString("default", in: "models"),
           current == provider.providerID || current.hasPrefix(provider.providerID + "-") {
            doc.removeKey("default", in: "models")
        }
        try ConfigFileIO.writeText(doc.serialize(), to: url)
    }

    func currentProviderIdentifier() -> String? {
        guard let url = CLITargetPaths.providerFile(for: .grok),
              let text = ConfigFileIO.readText(url) else {
            return nil
        }
        return TomlDocument(content: text).getString("default", in: "models")
    }

    private func backendName(for wire: ProviderWireAPI) -> String {
        switch wire {
        case .chatCompletions: return "chat_completions"
        case .responses: return "responses"
        case .anthropicMessages: return "messages"
        }
    }

    private func sectionKey(_ section: String) -> String {
        section
            .replacingOccurrences(of: "model.", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
    }
}
