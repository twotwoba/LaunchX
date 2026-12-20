import Foundation

protocol MCPConfigWriting {
    var target: AppTarget { get }
    /// - Parameters:
    ///   - servers: 需要写入的 server（已按 enabled + apps 过滤）
    ///   - managedNames: 上次由 LaunchX 管理的 server 名
    ///   - preserveUnmanaged: true 时只删除 managedNames，保留用户手工条目
    func sync(servers: [McpServer], managedNames: Set<String>, preserveUnmanaged: Bool) throws
    func importServers() -> [McpServer]
}

enum MCPWriterFactory {
    static func writer(for target: AppTarget) -> (any MCPConfigWriting)? {
        switch target {
        case .claude: return ClaudeMCPWriter()
        case .codex: return CodexMCPWriter()
        case .opencode: return OpenCodeMCPWriter()
        case .grok: return GrokMCPWriter()
        case .hermes: return HermesMCPWriter()
        case .pi: return PiMCPWriter()
        }
    }
}

extension McpServer {
    var transportKind: String {
        if let type = serverConfig["type"]?.stringValue?.lowercased(),
           ["stdio", "http", "sse"].contains(type) {
            return type
        }
        return serverConfig["url"] != nil ? "http" : "stdio"
    }

    var plainConfig: [String: Any] {
        serverConfig.mapValues { $0.value }
    }

    var commandText: String? {
        serverConfig["command"]?.stringValue
    }

    var argsList: [String] {
        (serverConfig["args"]?.arrayValue ?? []).compactMap { $0.stringValue }
    }

    var envVars: [String: String] {
        Self.stringMap(serverConfig["env"]?.value)
    }

    var remoteURL: String? {
        serverConfig["url"]?.stringValue
    }

    var headerMap: [String: String] {
        Self.stringMap(serverConfig["headers"]?.value)
    }

    var workingDirectory: String? {
        serverConfig["cwd"]?.stringValue
    }

    static func stringMap(_ value: Any?) -> [String: String] {
        guard let dict = value as? [String: Any] else { return [:] }
        return dict.compactMapValues { value in
            if let string = value as? String { return string }
            if let number = value as? NSNumber { return number.stringValue }
            return nil
        }
    }
}

// MARK: - Claude

struct ClaudeMCPWriter: MCPConfigWriting {
    var target: AppTarget { .claude }

    func sync(servers: [McpServer], managedNames: Set<String>, preserveUnmanaged: Bool) throws {
        guard let url = CLITargetPaths.mcpFile(for: .claude) else { return }
        var root = ConfigFileIO.readJSONObject(url) ?? [:]
        var existing = root["mcpServers"] as? [String: Any] ?? [:]

        if preserveUnmanaged {
            for name in managedNames { existing.removeValue(forKey: name) }
        } else {
            existing = [:]
        }

        for server in servers {
            existing[server.name] = server.plainConfig
        }
        root["mcpServers"] = existing
        try ConfigFileIO.writeJSONObject(root, to: url)
    }

    func importServers() -> [McpServer] {
        guard let url = CLITargetPaths.mcpFile(for: .claude),
              let root = ConfigFileIO.readJSONObject(url),
              let servers = root["mcpServers"] as? [String: Any] else {
            return []
        }
        return servers.compactMap { name, value in
            guard let config = value as? [String: Any] else { return nil }
            return McpServer(
                name: name,
                serverConfig: config.mapValues { AnyCodable($0) },
                apps: [.claude]
            )
        }
    }
}

// MARK: - Codex

struct CodexMCPWriter: MCPConfigWriting {
    var target: AppTarget { .codex }

    func sync(servers: [McpServer], managedNames: Set<String>, preserveUnmanaged: Bool) throws {
        guard let url = CLITargetPaths.mcpFile(for: .codex) else { return }

        var doc: TomlDocument
        if let text = ConfigFileIO.readText(url) {
            doc = TomlDocument(content: text)
        } else {
            doc = TomlDocument()
        }

        for section in doc.sectionsWithPrefix("mcp_servers.") {
            let name = section.replacingOccurrences(of: "mcp_servers.", with: "")
            if !preserveUnmanaged || managedNames.contains(name) {
                doc.removeSection(section)
            }
        }

        for server in servers {
            let section = "mcp_servers.\(server.name)"
            doc.removeSection(section)
            for (key, value) in server.serverConfig {
                doc.setRaw(key, value: TomlRender.value(value), in: section)
            }
        }

        try ConfigFileIO.writeText(doc.serialize(), to: url)
    }

    func importServers() -> [McpServer] {
        guard let url = CLITargetPaths.mcpFile(for: .codex),
              let text = ConfigFileIO.readText(url) else {
            return []
        }
        let doc = TomlDocument(content: text)
        return doc.sectionsWithPrefix("mcp_servers.").compactMap { section in
            let name = section.replacingOccurrences(of: "mcp_servers.", with: "")
            let values = doc.getAllTypedValues(in: section)
            guard !values.isEmpty else { return nil }
            return McpServer(
                name: name,
                serverConfig: values.mapValues { AnyCodable($0) },
                apps: [.codex]
            )
        }
    }
}

// MARK: - OpenCode

struct OpenCodeMCPWriter: MCPConfigWriting {
    var target: AppTarget { .opencode }

    func sync(servers: [McpServer], managedNames: Set<String>, preserveUnmanaged: Bool) throws {
        guard let url = CLITargetPaths.mcpFile(for: .opencode) else { return }
        var root = try OpenCodeConfigFile.read(url)
        var existing = Self.serverEntries(in: root)

        if preserveUnmanaged {
            for name in managedNames { existing.removeValue(forKey: name) }
        } else {
            existing = [:]
        }
        existing = existing.mapValues { OpenCodeProviderWriter.v1Server($0) }

        for server in servers {
            existing[server.name] = nativeEntry(for: server)
        }

        if existing.isEmpty {
            root.removeValue(forKey: "mcp")
        } else {
            root["mcp"] = existing
        }
        try OpenCodeConfigFile.write(root, to: url)
    }

    /// 0.14 的 MCP 是 `mcp.<name>`，且 local/remote 对象是 strict 的。
    /// `cwd`、`oauth`、`disabled` 会让整份配置加载失败。
    private func nativeEntry(for server: McpServer) -> [String: Any] {
        if server.transportKind == "stdio" {
            var entry: [String: Any] = [
                "type": "local",
                "command": ([server.commandText ?? ""] + server.argsList),
            ]
            if !server.envVars.isEmpty { entry["environment"] = server.envVars }
            return entry
        }

        var entry: [String: Any] = [
            "type": "remote",
            "url": server.remoteURL ?? "",
        ]
        if !server.headerMap.isEmpty {
            entry["headers"] = server.headerMap
        }
        return entry
    }

    private static func serverEntries(in root: [String: Any]) -> [String: Any] {
        let mcp = root["mcp"] as? [String: Any] ?? [:]
        var entries = mcp.filter { $0.key != "servers" && $0.key != "timeout" }
        if let nested = mcp["servers"] as? [String: Any] {
            for (name, value) in nested where entries[name] == nil {
                entries[name] = value
            }
        }
        return entries
    }

    func importServers() -> [McpServer] {
        guard let url = CLITargetPaths.mcpFile(for: .opencode),
              let root = try? OpenCodeConfigFile.read(url) else {
            return []
        }
        let entries = Self.serverEntries(in: root)

        return entries.compactMap { name, value in
            guard let entry = value as? [String: Any] else { return nil }
            let type = (entry["type"] as? String)?.lowercased() ?? ""
            var config: [String: Any] = [:]

            if type == "local" || entry["command"] != nil {
                let command = entry["command"] as? [String] ?? []
                if let first = command.first {
                    config["command"] = first
                    if command.count > 1 { config["args"] = Array(command.dropFirst()) }
                }
                if let environment = entry["environment"] as? [String: Any] {
                    config["env"] = environment
                }
                if let cwd = entry["cwd"] as? String { config["cwd"] = cwd }
            } else {
                config["type"] = "http"
                if let url = entry["url"] as? String { config["url"] = url }
                if let headers = entry["headers"] as? [String: Any] { config["headers"] = headers }
            }

            let isEnabled: Bool
            if let enabled = entry["enabled"] as? Bool {
                isEnabled = enabled
            } else {
                isEnabled = (entry["disabled"] as? Bool) != true
            }
            return McpServer(
                name: name,
                serverConfig: config.mapValues { AnyCodable($0) },
                isEnabled: isEnabled,
                apps: [.opencode]
            )
        }
    }
}

// MARK: - Grok

struct GrokMCPWriter: MCPConfigWriting {
    var target: AppTarget { .grok }

    func sync(servers: [McpServer], managedNames: Set<String>, preserveUnmanaged: Bool) throws {
        guard let url = CLITargetPaths.mcpFile(for: .grok) else { return }
        var doc: TomlDocument
        if let text = ConfigFileIO.readText(url) {
            doc = TomlDocument(content: text)
        } else {
            doc = TomlDocument()
        }

        for section in doc.sectionsWithPrefix("mcp_servers.") {
            let name = section.replacingOccurrences(of: "mcp_servers.", with: "")
            if !preserveUnmanaged || managedNames.contains(name) {
                doc.removeSection(section)
            }
        }

        for server in servers {
            let section = "mcp_servers.\(server.name)"
            doc.removeSection(section)
            if server.transportKind == "stdio" {
                doc.set("command", value: server.commandText ?? "", in: section)
                if !server.argsList.isEmpty {
                    doc.setRaw("args", value: TomlRender.array(server.argsList), in: section)
                }
                if !server.envVars.isEmpty {
                    doc.setRaw("env", value: TomlRender.map(server.envVars), in: section)
                }
            } else {
                doc.set("url", value: server.remoteURL ?? "", in: section)
                if !server.headerMap.isEmpty {
                    doc.setRaw("headers", value: TomlRender.map(server.headerMap), in: section)
                }
            }
            doc.setRaw("enabled", value: "true", in: section)
        }

        try ConfigFileIO.writeText(doc.serialize(), to: url)
    }

    func importServers() -> [McpServer] {
        guard let url = CLITargetPaths.mcpFile(for: .grok),
              let text = ConfigFileIO.readText(url) else {
            return []
        }
        let doc = TomlDocument(content: text)
        return doc.sectionsWithPrefix("mcp_servers.").compactMap { section in
            let name = section.replacingOccurrences(of: "mcp_servers.", with: "")
            let values = doc.getAllTypedValues(in: section)
            guard !values.isEmpty else { return nil }
            return McpServer(
                name: name,
                serverConfig: values.mapValues { AnyCodable($0) },
                isEnabled: (values["enabled"] as? Bool) ?? true,
                apps: [.grok]
            )
        }
    }
}

// MARK: - Hermes

struct HermesMCPWriter: MCPConfigWriting {
    var target: AppTarget { .hermes }

    func sync(servers: [McpServer], managedNames: Set<String>, preserveUnmanaged: Bool) throws {
        guard let url = CLITargetPaths.mcpFile(for: .hermes) else { return }
        var editor = YamlBlockEditor(text: ConfigFileIO.readText(url) ?? "")

        let existing = editor.nestedEntries(block: "mcp_servers")
        for name in existing {
            if !preserveUnmanaged || managedNames.contains(name) {
                editor.removeNestedEntry(block: "mcp_servers", entry: name)
            }
        }

        for server in servers {
            var lines = ["  \(server.name):"]
            if server.transportKind == "stdio" {
                lines.append("    command: \(YamlValue.scalar(server.commandText ?? ""))")
                if !server.argsList.isEmpty {
                    lines.append("    args: \(YamlValue.inlineList(server.argsList))")
                }
                if !server.envVars.isEmpty {
                    lines.append("    env: \(YamlValue.inlineMap(server.envVars))")
                }
            } else {
                lines.append("    url: \(YamlValue.scalar(server.remoteURL ?? ""))")
                if !server.headerMap.isEmpty {
                    lines.append("    headers: \(YamlValue.inlineMap(server.headerMap))")
                }
            }
            editor.setNestedEntry(block: "mcp_servers", entry: server.name, renderedEntry: lines)
        }

        try ConfigFileIO.writeText(editor.serialize(), to: url)
    }

    func importServers() -> [McpServer] {
        guard let url = CLITargetPaths.mcpFile(for: .hermes),
              let text = ConfigFileIO.readText(url) else {
            return []
        }
        let editor = YamlBlockEditor(text: text)
        return editor.nestedEntries(block: "mcp_servers").compactMap { name in
            let values = editor.nestedEntryValues(block: "mcp_servers", entry: name)
            var config: [String: Any] = [:]
            if let command = values["command"] {
                config["command"] = command
                if let args = values["args"] {
                    config["args"] = InlineYAML.list(args)
                }
                if let env = values["env"] {
                    config["env"] = InlineYAML.map(env)
                }
            } else if let url = values["url"] {
                config["type"] = "http"
                config["url"] = url
                if let headers = values["headers"] {
                    config["headers"] = InlineYAML.map(headers)
                }
            }
            guard !config.isEmpty else { return nil }
            return McpServer(
                name: name,
                serverConfig: config.mapValues { AnyCodable($0) },
                apps: [.hermes]
            )
        }
    }
}

// MARK: - Pi

struct PiMCPWriter: MCPConfigWriting {
    var target: AppTarget { .pi }

    func sync(servers: [McpServer], managedNames: Set<String>, preserveUnmanaged: Bool) throws {
        guard let url = CLITargetPaths.mcpFile(for: .pi) else { return }
        var root = ConfigFileIO.readJSONObject(url) ?? [:]
        var existing = root["mcpServers"] as? [String: Any] ?? [:]

        if preserveUnmanaged {
            for name in managedNames { existing.removeValue(forKey: name) }
        } else {
            existing = [:]
        }

        for server in servers {
            var entry: [String: Any] = [:]
            if server.transportKind == "stdio" {
                entry["command"] = server.commandText ?? ""
                if !server.argsList.isEmpty { entry["args"] = server.argsList }
                if !server.envVars.isEmpty { entry["env"] = server.envVars }
                if let cwd = server.workingDirectory { entry["cwd"] = cwd }
            } else {
                entry["url"] = server.remoteURL ?? ""
                if !server.headerMap.isEmpty { entry["headers"] = server.headerMap }
            }
            existing[server.name] = entry
        }

        root["mcpServers"] = existing
        try ConfigFileIO.writeJSONObject(root, to: url)
    }

    func importServers() -> [McpServer] {
        guard let url = CLITargetPaths.mcpFile(for: .pi),
              let root = ConfigFileIO.readJSONObject(url),
              let servers = root["mcpServers"] as? [String: Any] else {
            return []
        }
        return servers.compactMap { name, value in
            guard let config = value as? [String: Any] else { return nil }
            return McpServer(
                name: name,
                serverConfig: config.mapValues { AnyCodable($0) },
                isEnabled: (config["enabled"] as? Bool) ?? true,
                apps: [.pi]
            )
        }
    }
}

// MARK: - 渲染工具

enum TomlRender {
    static func value(_ anyCodable: AnyCodable) -> String {
        value(anyCodable.value)
    }

    static func value(_ value: Any) -> String {
        if let string = value as? String {
            return string.tomlQuoted
        }
        if let bool = value as? Bool {
            return bool ? "true" : "false"
        }
        if let int = value as? Int {
            return String(int)
        }
        if let double = value as? Double {
            return String(double)
        }
        if let array = value as? [Any] {
            return "[" + array.map { self.value($0) }.joined(separator: ", ") + "]"
        }
        if let dict = value as? [String: Any] {
            return map(dict.compactMapValues { $0 as? String })
        }
        return String(describing: value).tomlQuoted
    }

    static func array(_ values: [String]) -> String {
        "[" + values.map { $0.tomlQuoted }.joined(separator: ", ") + "]"
    }

    static func map(_ values: [String: String]) -> String {
        let items = values.keys.sorted().map { "\($0.tomlQuoted) = \(values[$0]!.tomlQuoted)" }
        return "{ " + items.joined(separator: ", ") + " }"
    }
}

enum InlineYAML {
    static func list(_ raw: String) -> [String] {
        let body = raw.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        return splitTopLevel(body).map(unquote).filter { !$0.isEmpty }
    }

    static func map(_ raw: String) -> [String: String] {
        let body = raw.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "{}"))
        var result: [String: String] = [:]
        for item in splitTopLevel(body) {
            guard let colon = firstUnquotedColon(in: item) else { continue }
            let key = unquote(String(item[..<colon]).trimmingCharacters(in: .whitespaces))
            let value = unquote(String(item[item.index(after: colon)...]).trimmingCharacters(in: .whitespaces))
            result[key] = value
        }
        return result
    }

    private static func splitTopLevel(_ input: String) -> [String] {
        var result: [String] = []
        var current = ""
        var depth = 0
        var inSingle = false
        var inDouble = false
        var escaped = false

        for char in input {
            if inDouble {
                current.append(char)
                if escaped { escaped = false }
                else if char == "\\" { escaped = true }
                else if char == "\"" { inDouble = false }
                continue
            }
            if inSingle {
                current.append(char)
                if char == "'" { inSingle = false }
                continue
            }
            switch char {
            case "\"":
                inDouble = true
                current.append(char)
            case "'":
                inSingle = true
                current.append(char)
            case "[", "{":
                depth += 1
                current.append(char)
            case "]", "}":
                depth -= 1
                current.append(char)
            case "," where depth == 0:
                result.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            default:
                current.append(char)
            }
        }
        if !current.trimmingCharacters(in: .whitespaces).isEmpty {
            result.append(current.trimmingCharacters(in: .whitespaces))
        }
        return result
    }

    private static func firstUnquotedColon(in input: String) -> String.Index? {
        var inSingle = false
        var inDouble = false
        var escaped = false
        var index = input.startIndex
        while index < input.endIndex {
            let char = input[index]
            if inDouble {
                if escaped { escaped = false }
                else if char == "\\" { escaped = true }
                else if char == "\"" { inDouble = false }
            } else if inSingle {
                if char == "'" { inSingle = false }
            } else {
                if char == "\"" { inDouble = true }
                else if char == "'" { inSingle = true }
                else if char == ":" { return index }
            }
            index = input.index(after: index)
        }
        return nil
    }

    private static func unquote(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespaces)
        if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
            value = String(value.dropFirst().dropLast())
            value = value
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
        } else if value.count >= 2, value.hasPrefix("'"), value.hasSuffix("'") {
            value = String(value.dropFirst().dropLast())
                .replacingOccurrences(of: "''", with: "'")
        }
        return value
    }
}
