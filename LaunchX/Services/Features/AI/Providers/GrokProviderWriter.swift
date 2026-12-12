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
        let model = try values.requireModel()

        var doc: TomlDocument
        if let text = ConfigFileIO.readText(url) {
            doc = TomlDocument(content: text)
        } else {
            doc = TomlDocument()
        }

        // 清理旧的 LaunchX 托管 model 段
        for section in doc.sectionsWithPrefix("model.") where section.contains("launchx-") {
            doc.removeSection(section)
        }

        let section = "model.\"\(values.providerID)\""
        doc.set("name", value: provider.name, in: section)
        doc.set("model", value: model, in: section)
        doc.set("base_url", value: baseURL, in: section)
        doc.set("api_backend", value: backendName(for: values.wireAPI), in: section)
        doc.setRaw("context_window", value: String(values.contextWindow), in: section)

        if let key = values.apiKey, !key.isEmpty {
            if values.wireAPI == .anthropicMessages {
                let headers = "{ \"x-api-key\" = \(key.tomlQuoted), \"anthropic-version\" = \"2023-06-01\" }"
                doc.setRaw("extra_headers", value: headers, in: section)
            } else {
                doc.set("api_key", value: key, in: section)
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
        let section = "model.\"\(provider.providerID)\""
        guard doc.hasSection(section) else { return }

        doc.removeSection(section)
        if doc.getString("default", in: "models") == provider.providerID {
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
}
