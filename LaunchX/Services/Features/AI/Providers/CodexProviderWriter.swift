import Foundation

/// Codex：~/.codex/config.toml 的 model / model_providers 段
struct CodexProviderWriter: ProviderConfigWriting {
    var target: AppTarget { .codex }

    func apply(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .codex) else {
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

        for section in doc.sectionsWithPrefix("model_providers.") {
            doc.removeSection(section)
        }

        doc.set("model", value: model)
        doc.set("model_provider", value: provider.codexProviderID)

        let section = "model_providers.\(provider.codexProviderID)"
        doc.set("name", value: provider.name, in: section)
        doc.set("base_url", value: baseURL, in: section)
        doc.set("wire_api", value: "responses", in: section)

        if let key = values.apiKey, !key.isEmpty {
            doc.set("experimental_bearer_token", value: key, in: section)
        } else {
            doc.set("env_key", value: provider.codexEnvKey, in: section)
        }

        try ConfigFileIO.writeText(doc.serialize(), to: url)
        try? removeLegacyShellBlock()
    }

    func remove(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .codex),
              let text = ConfigFileIO.readText(url) else {
            return
        }
        let doc = TomlDocument(content: text)
        let section = "model_providers.\(provider.codexProviderID)"
        guard doc.hasSection(section) else { return }

        let base = doc.getString("base_url", in: section)
        if let providerBase = provider.baseUrl, let base, base != providerBase {
            return
        }

        doc.removeSection(section)
        if doc.getString("model_provider") == provider.codexProviderID {
            doc.removeTopLevelKey("model_provider")
            doc.removeTopLevelKey("model")
        }
        try ConfigFileIO.writeText(doc.serialize(), to: url)
    }

    func currentProviderIdentifier() -> String? {
        guard let url = CLITargetPaths.providerFile(for: .codex),
              let text = ConfigFileIO.readText(url) else {
            return nil
        }
        return TomlDocument(content: text).getString("model_provider")
    }

    private func removeLegacyShellBlock() throws {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let candidates = [home + "/.zshrc", home + "/.bashrc", home + "/.profile"]
        let beginMarker = "# >>> LaunchX Codex >>>"
        let endMarker = "# <<< LaunchX Codex <<<"

        for path in candidates {
            guard fm.fileExists(atPath: path),
                  let content = try? String(contentsOfFile: path, encoding: .utf8),
                  content.contains(beginMarker), content.contains(endMarker),
                  let beginRange = content.range(of: beginMarker),
                  let endRange = content.range(of: endMarker) else {
                continue
            }
            var updated = content
            updated.removeSubrange(beginRange.lowerBound..<endRange.upperBound)
            while updated.contains("\n\n\n") {
                updated = updated.replacingOccurrences(of: "\n\n\n", with: "\n\n")
            }
            try updated.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }
}
