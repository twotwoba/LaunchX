import Foundation

/// 各 CLI 用户级配置路径解析
enum CLITargetPaths {
    private static let fm = FileManager.default

    // MARK: - 根目录

    static func homeDirectory() -> URL {
        fm.homeDirectoryForCurrentUser
    }

    static func rootDirectory(for target: AppTarget) -> URL {
        let home = homeDirectory()
        switch target {
        case .claude:
            return expand(ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"])
                ?? home.appendingPathComponent(".claude", isDirectory: true)
        case .codex:
            return expand(ProcessInfo.processInfo.environment["CODEX_HOME"])
                ?? home.appendingPathComponent(".codex", isDirectory: true)
        case .opencode:
            let base = expand(ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"])
                ?? home.appendingPathComponent(".config", isDirectory: true)
            return base.appendingPathComponent("opencode", isDirectory: true)
        case .grok:
            return expand(ProcessInfo.processInfo.environment["GROK_HOME"])
                ?? home.appendingPathComponent(".grok", isDirectory: true)
        case .hermes:
            return expand(ProcessInfo.processInfo.environment["HERMES_HOME"])
                ?? home.appendingPathComponent(".hermes", isDirectory: true)
        case .pi:
            return expand(ProcessInfo.processInfo.environment["PI_CODING_AGENT_DIR"])
                ?? home.appendingPathComponent(".pi/agent", isDirectory: true)
        }
    }

    // MARK: - Provider 配置

    static func providerFile(for target: AppTarget) -> URL? {
        let root = rootDirectory(for: target)
        switch target {
        case .claude:
            return root.appendingPathComponent("settings.json")
        case .codex:
            return root.appendingPathComponent("config.toml")
        case .opencode:
            return openCodeConfigFile(in: root)
        case .grok:
            return root.appendingPathComponent("config.toml")
        case .hermes:
            return root.appendingPathComponent("config.yaml")
        case .pi:
            return root.appendingPathComponent("models.json")
        }
    }

    static func piSettingsFile() -> URL {
        rootDirectory(for: .pi).appendingPathComponent("settings.json")
    }

    static func hermesEnvFile() -> URL {
        rootDirectory(for: .hermes).appendingPathComponent(".env")
    }

    static func openCodeKeyFile(for providerID: String) -> URL {
        rootDirectory(for: .opencode)
            .appendingPathComponent("launchx-keys", isDirectory: true)
            .appendingPathComponent(providerID)
    }

    // MARK: - MCP 配置

    static func mcpFile(for target: AppTarget) -> URL? {
        switch target {
        case .claude:
            return homeDirectory().appendingPathComponent(".claude.json")
        case .codex, .grok, .hermes:
            return providerFile(for: target)
        case .opencode:
            return providerFile(for: .opencode)
        case .pi:
            return rootDirectory(for: .pi).appendingPathComponent("mcp.json")
        }
    }

    // MARK: - Skills

    /// 写入软链的目标目录
    static func skillsWriteDirectory(for target: AppTarget) -> URL {
        switch target {
        case .claude:
            return rootDirectory(for: .claude).appendingPathComponent("skills", isDirectory: true)
        case .codex, .opencode, .pi:
            return homeDirectory().appendingPathComponent(".agents/skills", isDirectory: true)
        case .grok:
            return rootDirectory(for: .grok).appendingPathComponent("skills", isDirectory: true)
        case .hermes:
            return rootDirectory(for: .hermes).appendingPathComponent("skills", isDirectory: true)
        }
    }

    /// 扫描/导入时读取的目录（含兼容目录）
    static func skillsScanDirectories(for target: AppTarget) -> [URL] {
        switch target {
        case .claude:
            return [skillsWriteDirectory(for: .claude)]
        case .codex:
            return [skillsWriteDirectory(for: .codex)]
        case .opencode:
            return [
                skillsWriteDirectory(for: .opencode),
                rootDirectory(for: .opencode).appendingPathComponent("skills", isDirectory: true),
                rootDirectory(for: .claude).appendingPathComponent("skills", isDirectory: true),
            ]
        case .grok:
            return [
                skillsWriteDirectory(for: .grok),
                rootDirectory(for: .claude).appendingPathComponent("skills", isDirectory: true),
            ]
        case .hermes:
            return [skillsWriteDirectory(for: .hermes)]
        case .pi:
            return [
                skillsWriteDirectory(for: .pi),
                rootDirectory(for: .pi).appendingPathComponent("skills", isDirectory: true),
            ]
        }
    }

    // MARK: - Context

    static func contextFile(for target: AppTarget) -> URL? {
        let root = rootDirectory(for: target)
        switch target {
        case .claude:
            return root.appendingPathComponent("CLAUDE.md")
        case .codex:
            return root.appendingPathComponent("AGENTS.md")
        case .opencode:
            return root.appendingPathComponent("AGENTS.md")
        case .grok:
            return root.appendingPathComponent("rules/launchx-context.md")
        case .pi:
            return root.appendingPathComponent("AGENTS.md")
        case .hermes:
            return nil
        }
    }

    // MARK: - 安装检测

    static func isInstalled(_ target: AppTarget) -> Bool {
        let root = rootDirectory(for: target)
        if fm.fileExists(atPath: root.path) {
            return true
        }
        return binaryPath(for: target) != nil
    }

    private static func binaryPath(for target: AppTarget) -> String? {
        let home = homeDirectory()
        let candidates: [String]
        switch target {
        case .claude:
            candidates = ["/opt/homebrew/bin/claude", "/usr/local/bin/claude", home.appendingPathComponent(".local/bin/claude").path]
        case .codex:
            candidates = ["/opt/homebrew/bin/codex", "/usr/local/bin/codex", home.appendingPathComponent(".local/bin/codex").path]
        case .opencode:
            candidates = ["/opt/homebrew/bin/opencode", "/usr/local/bin/opencode", home.appendingPathComponent(".opencode/bin/opencode").path]
        case .grok:
            candidates = [
                "/opt/homebrew/bin/grok",
                "/usr/local/bin/grok",
                home.appendingPathComponent(".local/bin/grok").path,
                rootDirectory(for: .grok).appendingPathComponent("bin/grok").path,
            ]
        case .hermes:
            candidates = ["/opt/homebrew/bin/hermes", "/usr/local/bin/hermes", home.appendingPathComponent(".local/bin/hermes").path]
        case .pi:
            candidates = ["/opt/homebrew/bin/pi", "/usr/local/bin/pi", home.appendingPathComponent(".local/bin/pi").path]
        }
        return candidates.first { fm.fileExists(atPath: $0) }
    }

    // MARK: - 工具

    private static func openCodeConfigFile(in root: URL) -> URL {
        let jsonc = root.appendingPathComponent("opencode.jsonc")
        if fm.fileExists(atPath: jsonc.path) {
            return jsonc
        }
        return root.appendingPathComponent("opencode.json")
    }

    private static func expand(_ raw: String?) -> URL? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if raw.hasPrefix("~/") {
            return homeDirectory().appendingPathComponent(String(raw.dropFirst(2)))
        }
        return URL(fileURLWithPath: raw, isDirectory: true)
    }
}
