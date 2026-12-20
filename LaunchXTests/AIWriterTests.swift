import AppKit
import XCTest
@testable import LaunchX

final class AIWriterTests: XCTestCase {
    private var tempRoot: URL!
    private var savedEnv: [String: String?] = [:]

    private let envKeys = [
        "CLAUDE_CONFIG_DIR", "CODEX_HOME", "XDG_CONFIG_HOME",
        "GROK_HOME", "PI_CODING_AGENT_DIR",
    ]

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LaunchX-AIWriterTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)

        for key in envKeys {
            savedEnv[key] = ProcessInfo.processInfo.environment[key]
        }
        setenv("CLAUDE_CONFIG_DIR", tempRoot.appendingPathComponent("claude").path, 1)
        setenv("CODEX_HOME", tempRoot.appendingPathComponent("codex").path, 1)
        setenv("XDG_CONFIG_HOME", tempRoot.appendingPathComponent("xdg").path, 1)
        setenv("GROK_HOME", tempRoot.appendingPathComponent("grok").path, 1)
        setenv("PI_CODING_AGENT_DIR", tempRoot.appendingPathComponent("pi").path, 1)
    }

    override func tearDownWithError() throws {
        for key in envKeys {
            if let value = savedEnv[key] ?? nil {
                setenv(key, value, 1)
            } else {
                unsetenv(key)
            }
        }
        try? FileManager.default.removeItem(at: tempRoot)
    }

    private func provider(
        name: String = "Acme",
        key: String? = "sk-test",
        base: String = "https://api.acme.example/v1",
        model: String = "qwen3-coder",
        wire: ProviderWireAPI = .chatCompletions,
        apps: Set<AppTarget>,
        extraModels: [String] = []
    ) -> ClaudeProvider {
        var config: [String: String] = ["BASE_URL": base, "MODEL": model]
        if let key { config["API_KEY"] = key }
        return ClaudeProvider(
            name: name,
            settingsConfig: config,
            apps: apps,
            wireAPI: wire,
            currentApps: apps,
            extraModels: extraModels
        )
    }

    // MARK: - Icons

    func testBrandAssetsAreAvailable() {
        for target in AppTarget.allCases {
            guard let name = target.iconImageName else {
                XCTFail("missing iconImageName for \(target.rawValue)")
                continue
            }
            XCTAssertNotNil(NSImage(named: name), "missing asset \(name)")
        }
    }

    // MARK: - Grok

    func testGrokProviderWriter() throws {
        let p = provider(apps: [.grok])
        try GrokProviderWriter().apply(p)

        let url = try XCTUnwrap(CLITargetPaths.providerFile(for: .grok))
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.contains("default = \"\(p.providerID)\""))
        XCTAssertTrue(text.contains("api_backend = \"chat_completions\""))
        XCTAssertTrue(text.contains("api_key = \"sk-test\""))
        XCTAssertTrue(text.contains("base_url = \"https://api.acme.example/v1\""))
    }

    func testGrokAnthropicWireUsesExtraHeaders() throws {
        let p = provider(wire: .anthropicMessages, apps: [.grok])
        try GrokProviderWriter().apply(p)

        let url = try XCTUnwrap(CLITargetPaths.providerFile(for: .grok))
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.contains("api_backend = \"messages\""))
        XCTAssertTrue(text.contains("\"x-api-key\" = \"sk-test\""))
        XCTAssertFalse(text.contains("api_key = \"sk-test\""))
    }

    // MARK: - Pi

    func testPiProviderWriter() throws {
        let p = provider(wire: .responses, apps: [.pi])
        try PiProviderWriter().apply(p)

        let url = try XCTUnwrap(CLITargetPaths.providerFile(for: .pi))
        let json = try XCTUnwrap(ConfigFileIO.readJSONObject(url))
        let providers = try XCTUnwrap(json["providers"] as? [String: Any])
        let entry = try XCTUnwrap(providers[p.providerID] as? [String: Any])
        XCTAssertEqual(entry["baseUrl"] as? String, "https://api.acme.example/v1")
        XCTAssertEqual(entry["api"] as? String, "openai-responses")
        XCTAssertEqual(entry["apiKey"] as? String, "sk-test")

        let settings = try XCTUnwrap(ConfigFileIO.readJSONObject(CLITargetPaths.piSettingsFile()))
        XCTAssertEqual(settings["defaultProvider"] as? String, p.providerID)
        XCTAssertEqual(settings["defaultModel"] as? String, "qwen3-coder")
    }

    // MARK: - OpenCode

    func testOpenCodeProviderWriterMergesAndKeepsOtherProviders() throws {
        let root = CLITargetPaths.rootDirectory(for: .opencode)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("opencode.jsonc")
        let original = """
        {
          // keep me
          "model": "other/model",
          "providers": {
            "other": { "name": "Other", "package": "pkg" }
          },
          "mcp": { "servers": {} }
        }
        """
        try original.write(to: url, atomically: true, encoding: .utf8)

        let p = provider(wire: .anthropicMessages, apps: [.opencode])
        try OpenCodeProviderWriter().apply(p)

        let json = try XCTUnwrap(OpenCodeConfigFile.read(url))
        XCTAssertNil(json["providers"])
        XCTAssertNil(json["mcp"])
        let providers = try XCTUnwrap(json["provider"] as? [String: Any])
        XCTAssertNotNil(providers["other"])
        let entry = try XCTUnwrap(providers[p.providerID] as? [String: Any])
        XCTAssertEqual(entry["npm"] as? String, "@ai-sdk/anthropic")
        let options = try XCTUnwrap(entry["options"] as? [String: Any])
        XCTAssertEqual(options["baseURL"] as? String, "https://api.acme.example/v1")
        XCTAssertEqual(json["model"] as? String, "\(p.providerID)/qwen3-coder")

        let keyURL = CLITargetPaths.openCodeKeyFile(for: p.providerID)
        XCTAssertEqual(try String(contentsOf: keyURL, encoding: .utf8), "sk-test")
    }

    func testOpenCodeKeepsExistingV1Provider() throws {
        let url = try XCTUnwrap(CLITargetPaths.providerFile(for: .opencode))
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try #"{"provider": {"old": {"name": "Old", "npm": "@ai-sdk/openai-compatible"}}}"#
            .write(to: url, atomically: true, encoding: .utf8)

        let p = provider(apps: [.opencode])
        try OpenCodeProviderWriter().apply(p)

        let json = try XCTUnwrap(OpenCodeConfigFile.read(url))
        let providers = try XCTUnwrap(json["provider"] as? [String: Any])
        XCTAssertNotNil(providers["old"])
        let entry = try XCTUnwrap(providers[p.providerID] as? [String: Any])
        XCTAssertEqual(entry["npm"] as? String, "@ai-sdk/openai-compatible")
    }

    func testClaudeRoleModelsAndOpusPlan() throws {
        var p = provider(
            model: "opusplan",
            wire: .anthropicMessages,
            apps: [.claude]
        )
        p.settingsConfig["ANTHROPIC_DEFAULT_OPUS_MODEL"] = "claude-opus-4-6"
        p.settingsConfig["ANTHROPIC_DEFAULT_SONNET_MODEL"] = "claude-sonnet-4-5"
        p.settingsConfig["ANTHROPIC_DEFAULT_HAIKU_MODEL"] = "claude-haiku-4-5"
        try ClaudeProviderWriter().apply(p)

        let url = try XCTUnwrap(CLITargetPaths.providerFile(for: .claude))
        let root = try XCTUnwrap(ConfigFileIO.readJSONObject(url))
        let env = try XCTUnwrap(root["env"] as? [String: Any])

        XCTAssertEqual(env["ANTHROPIC_MODEL"] as? String, "opusplan")
        XCTAssertEqual(env["ANTHROPIC_DEFAULT_OPUS_MODEL"] as? String, "claude-opus-4-6")
        XCTAssertEqual(env["ANTHROPIC_DEFAULT_SONNET_MODEL"] as? String, "claude-sonnet-4-5")
        XCTAssertEqual(env["ANTHROPIC_DEFAULT_HAIKU_MODEL"] as? String, "claude-haiku-4-5")
    }

    // MARK: - 多模型

    func testOpenCodeWritesMultipleModels() throws {
        let p = provider(apps: [.opencode], extraModels: ["gpt-5", "claude-opus-4-6"])
        try OpenCodeProviderWriter().apply(p)

        let url = try XCTUnwrap(CLITargetPaths.providerFile(for: .opencode))
        let json = try XCTUnwrap(OpenCodeConfigFile.read(url))
        let providers = try XCTUnwrap(json["provider"] as? [String: Any])
        let entry = try XCTUnwrap(providers[p.providerID] as? [String: Any])
        let models = try XCTUnwrap(entry["models"] as? [String: Any])

        XCTAssertEqual(Set(models.keys), ["qwen3-coder", "gpt-5", "claude-opus-4-6"])
        XCTAssertEqual(json["model"] as? String, "\(p.providerID)/qwen3-coder")
    }

    func testGrokWritesMultipleModelsAndScopesCleanup() throws {
        let other = provider(name: "Other", model: "other-model", apps: [.grok])
        try GrokProviderWriter().apply(other)

        let p = provider(apps: [.grok], extraModels: ["gpt-5", "claude-opus-4-6"])
        try GrokProviderWriter().apply(p)

        let url = try XCTUnwrap(CLITargetPaths.providerFile(for: .grok))
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.contains("[model.\"\(p.providerID)\"]"))
        XCTAssertTrue(text.contains("[model.\"\(p.providerID)-2\"]"))
        XCTAssertTrue(text.contains("[model.\"\(p.providerID)-3\"]"))
        XCTAssertTrue(text.contains("[model.\"\(other.providerID)\"]"))
        XCTAssertTrue(text.contains("default = \"\(p.providerID)\""))
    }

    func testPiWritesMultipleModels() throws {
        let p = provider(apps: [.pi], extraModels: ["gpt-5", "claude-opus-4-6"])
        try PiProviderWriter().apply(p)

        let url = try XCTUnwrap(CLITargetPaths.providerFile(for: .pi))
        let root = try XCTUnwrap(ConfigFileIO.readJSONObject(url))
        let providers = try XCTUnwrap(root["providers"] as? [String: Any])
        let entry = try XCTUnwrap(providers[p.providerID] as? [String: Any])
        let models = try XCTUnwrap(entry["models"] as? [[String: Any]])

        XCTAssertEqual(models.count, 3)
        XCTAssertEqual(models.compactMap { $0["id"] as? String },
                       ["qwen3-coder", "gpt-5", "claude-opus-4-6"])
    }

    func testGrokMCPWriterPreservesUnmanagedServers() throws {
        let url = try XCTUnwrap(CLITargetPaths.mcpFile(for: .grok))
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let original = """
        # grok config
        [mcp_servers.user-managed]
        command = "user-cmd"
        """
        try original.write(to: url, atomically: true, encoding: .utf8)

        let server = McpServer(
            name: "launchx-managed",
            serverConfig: [
                "command": AnyCodable("npx"),
                "args": AnyCodable(["-y", "server"]),
            ],
            apps: [.grok]
        )
        try GrokMCPWriter().sync(
            servers: [server],
            managedNames: ["old-managed"],
            preserveUnmanaged: true
        )

        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.contains("[mcp_servers.user-managed]"))
        XCTAssertTrue(text.contains("[mcp_servers.launchx-managed]"))
        XCTAssertTrue(text.contains("# grok config"))
    }

    func testPiMCPWriter() throws {
        let server = McpServer(
            name: "docs",
            serverConfig: [
                "url": AnyCodable("https://mcp.example.com/mcp"),
                "headers": AnyCodable(["Authorization": "Bearer x"]),
            ],
            apps: [.pi]
        )
        try PiMCPWriter().sync(servers: [server], managedNames: [], preserveUnmanaged: true)

        let url = try XCTUnwrap(CLITargetPaths.mcpFile(for: .pi))
        let json = try XCTUnwrap(ConfigFileIO.readJSONObject(url))
        let servers = try XCTUnwrap(json["mcpServers"] as? [String: Any])
        let entry = try XCTUnwrap(servers["docs"] as? [String: Any])
        XCTAssertEqual(entry["url"] as? String, "https://mcp.example.com/mcp")
    }

}
