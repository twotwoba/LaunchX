import Foundation

/// OpenCode：~/.config/opencode/opencode.json(c)
///
/// 写入 v1 形状（`provider` + `npm` + `options`，MCP 扁平放在 `mcp.<name>`）。
/// 已安装的 OpenCode 0.14 会拒绝 v2 的 `providers` 和 `mcp.servers`；
/// v2 仍会把这份 v1 配置归一化后读取。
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
        var providers = Self.loadProviders(from: root)

        var entry: [String: Any] = [
            "name": provider.name,
            "npm": npmPackage(for: values.wireAPI),
        ]
        var options: [String: Any] = ["baseURL": baseURL]
        if let key = values.apiKey, !key.isEmpty {
            let keyURL = CLITargetPaths.openCodeKeyFile(for: values.providerID)
            try ConfigFileIO.writeText(key, to: keyURL)
            options["apiKey"] = "{file:\(keyURL.path)}"
        }
        entry["options"] = options

        var modelEntries: [String: Any] = [:]
        for modelID in values.models {
            modelEntries[modelID] = [
                "id": modelID,
                "name": modelID,
            ]
        }
        entry["models"] = modelEntries
        providers[values.providerID] = entry

        root["provider"] = providers
        root.removeValue(forKey: "providers")
        Self.flattenMCP(&root)

        if provider.currentApps.contains(.opencode), let model = values.model {
            root["model"] = "\(values.providerID)/\(model)"
        }

        try OpenCodeConfigFile.write(root, to: url)
    }

    func remove(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .opencode) else { return }
        var root = try OpenCodeConfigFile.read(url)
        var providers = Self.loadProviders(from: root)
        guard providers[provider.providerID] != nil else {
            root.removeValue(forKey: "providers")
            Self.flattenMCP(&root)
            try OpenCodeConfigFile.write(root, to: url)
            return
        }

        providers.removeValue(forKey: provider.providerID)
        if providers.isEmpty {
            root.removeValue(forKey: "provider")
        } else {
            root["provider"] = providers
        }
        root.removeValue(forKey: "providers")

        if let model = root["model"] as? String,
           model.hasPrefix("\(provider.providerID)/") {
            root.removeValue(forKey: "model")
        }
        Self.flattenMCP(&root)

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

    /// 合并 v1 `provider` 与 v2 `providers`，后者转成 0.14 能接受的字段。
    static func loadProviders(from root: [String: Any]) -> [String: Any] {
        var providers = root["provider"] as? [String: Any] ?? [:]
        guard let legacy = root["providers"] as? [String: Any] else { return providers }
        for (id, value) in legacy {
            guard providers[id] == nil, let entry = value as? [String: Any] else { continue }
            providers[id] = migrateV2Entry(entry)
        }
        return providers
    }

    /// 0.14 把 `mcp` 当成 server 表。`mcp.servers` 会被当成一个叫 servers 的 server，且没有 `type`。
    static func flattenMCP(_ root: inout [String: Any]) {
        guard var mcp = root["mcp"] as? [String: Any] else { return }
        if let nested = mcp.removeValue(forKey: "servers") as? [String: Any] {
            for (name, value) in nested where mcp[name] == nil {
                mcp[name] = v1Server(value)
            }
        }
        mcp.removeValue(forKey: "timeout")
        if mcp.isEmpty {
            root.removeValue(forKey: "mcp")
        } else {
            root["mcp"] = mcp
        }
    }

    private static func migrateV2Entry(_ entry: [String: Any]) -> [String: Any] {
        var migrated: [String: Any] = [:]
        if let name = entry["name"] { migrated["name"] = name }
        if let npm = entry["npm"] as? String {
            migrated["npm"] = npm
        } else if let package = entry["package"] as? String {
            migrated["npm"] = v1Package(package)
        }
        if let api = entry["api"] { migrated["api"] = api }
        if let env = entry["env"] { migrated["env"] = env }
        if let options = entry["options"] ?? entry["settings"] {
            migrated["options"] = options
        }
        if let models = entry["models"] as? [String: Any] {
            var converted: [String: Any] = [:]
            for (key, value) in models {
                guard var model = value as? [String: Any] else { continue }
                let modelID = (model["modelID"] as? String) ?? (model["id"] as? String) ?? key
                model.removeValue(forKey: "modelID")
                model["id"] = modelID
                if model["name"] == nil { model["name"] = modelID }
                converted[modelID] = model
            }
            migrated["models"] = converted
        }
        return migrated
    }

    /// v2 server 上的 `disabled` / `oauth` / `cwd` 会被 0.14 的 strict schema 拒绝。
    static func v1Server(_ value: Any) -> Any {
        guard var entry = value as? [String: Any] else { return value }
        if let disabled = entry["disabled"] as? Bool {
            entry["enabled"] = !disabled
        }
        entry.removeValue(forKey: "disabled")
        entry.removeValue(forKey: "oauth")
        entry.removeValue(forKey: "cwd")
        entry.removeValue(forKey: "codemode")
        entry.removeValue(forKey: "protocol")
        entry.removeValue(forKey: "pool")
        if let timeout = entry["timeout"], timeout is [String: Any] {
            entry.removeValue(forKey: "timeout")
        }
        return entry
    }

    private func npmPackage(for wire: ProviderWireAPI) -> String {
        switch wire {
        case .chatCompletions:
            return "@ai-sdk/openai-compatible"
        case .responses:
            return "@ai-sdk/openai"
        case .anthropicMessages:
            return "@ai-sdk/anthropic"
        }
    }

    private static func v1Package(_ package: String) -> String {
        let trimmed = package.hasPrefix("aisdk:") ? String(package.dropFirst(6)) : package
        switch trimmed {
        case "@opencode/ai/providers/openai-compatible":
            return "@ai-sdk/openai-compatible"
        case "@opencode/ai/providers/openai-compatible/responses":
            return "@ai-sdk/openai"
        case "@opencode/ai/providers/anthropic-compatible":
            return "@ai-sdk/anthropic"
        default:
            return trimmed
        }
    }
}
