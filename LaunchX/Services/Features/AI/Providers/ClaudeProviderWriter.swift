import Foundation

/// Claude Code：~/.claude/settings.json 的 env 段
struct ClaudeProviderWriter: ProviderConfigWriting {
    var target: AppTarget { .claude }

    func apply(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .claude) else {
            throw ProviderConfigError.invalidConfig(target.displayName, "找不到配置路径")
        }

        var config = ConfigFileIO.readJSONObject(url) ?? [:]
        config["env"] = provider.claudeEnvConfig
        try ConfigFileIO.writeJSONObject(config, to: url)
    }

    func remove(_ provider: ClaudeProvider) throws {
        guard let url = CLITargetPaths.providerFile(for: .claude),
              var config = ConfigFileIO.readJSONObject(url),
              var env = config["env"] as? [String: Any] else {
            return
        }

        let liveBase = env["ANTHROPIC_BASE_URL"] as? String
        let liveToken = (env["ANTHROPIC_AUTH_TOKEN"] as? String) ?? (env["ANTHROPIC_API_KEY"] as? String)
        let matches = (liveBase != nil && liveBase == provider.baseUrl)
            || (liveToken != nil && liveToken == provider.apiKey)
        guard matches else { return }

        for key in ["ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_API_KEY", "ANTHROPIC_BASE_URL",
                    "ANTHROPIC_MODEL", "ANTHROPIC_SMALL_FAST_MODEL"] {
            env.removeValue(forKey: key)
        }
        config["env"] = env
        try ConfigFileIO.writeJSONObject(config, to: url)
    }

    func currentProviderIdentifier() -> String? {
        guard let url = CLITargetPaths.providerFile(for: .claude),
              let config = ConfigFileIO.readJSONObject(url),
              let env = config["env"] as? [String: Any] else {
            return nil
        }
        return env["ANTHROPIC_BASE_URL"] as? String
    }
}
