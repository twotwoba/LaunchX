import Combine
import Foundation

/// Claude Code MCP 服务器管理服务
@MainActor
final class ClaudeMcpService: ObservableObject {
    static let shared = ClaudeMcpService()

    @Published var servers: [McpServer] = []

    private let store = ClaudeDataStore.shared

    private init() {
        loadData()
    }

    // MARK: - 数据加载

    private func loadData() {
        servers = store.loadMcpServers()
    }

    private func persistData() throws {
        try store.saveMcpServers(servers)
    }

    // MARK: - 验证

    /// 验证 MCP 服务器配置
    func validateConfig(_ config: [String: AnyCodable]) -> String? {
        let typeStr = config["type"]?.stringValue ?? ""
        if typeStr == "http" || typeStr == "sse" {
            guard let url = config["url"]?.stringValue, !url.isEmpty else {
                return "HTTP/SSE 类型服务器必须包含 url 字段"
            }
            return nil
        }
        // stdio（默认）
        guard let command = config["command"]?.stringValue, !command.isEmpty else {
            return "stdio 类型服务器必须包含 command 字段"
        }
        return nil
    }

    // MARK: - CRUD

    /// 添加 MCP
    @discardableResult
    func addServer(_ server: McpServer) throws -> String? {
        if let error = validateConfig(server.serverConfig) {
            return error
        }
        servers.append(server)
        try persistData()
        if server.isEnabled {
            try syncAll()
        }
        return nil
    }

    /// 更新 MCP
    func updateServer(_ server: McpServer) throws {
        guard let index = servers.firstIndex(where: { $0.id == server.id }) else { return }
        servers[index] = server
        try persistData()
        if server.isEnabled {
            try syncAll()
        }
    }

    /// 删除 MCP
    func deleteServer(_ server: McpServer) throws {
        servers.removeAll { $0.id == server.id }
        try persistData()
        try syncAll()
    }

    // MARK: - 启用/禁用

    /// 切换 MCP 服务器启用状态
    func toggleEnabled(_ server: McpServer) throws {
        guard let index = servers.firstIndex(where: { $0.id == server.id }) else { return }
        servers[index].isEnabled.toggle()
        try persistData()
        try syncAll()
    }

    // MARK: - 同步

    /// 按各服务器的 apps 字段分发同步到 6 个 CLI
    func syncAll() throws {
        let managed = store.loadManagedMCPNames()
        var updated = managed

        for target in AppTarget.allCases {
            guard let writer = MCPWriterFactory.writer(for: target) else { continue }
            let targetServers = servers.filter { $0.isEnabled && $0.apps.contains(target) }
            let preserveUnmanaged = target != .claude && target != .codex

            try writer.sync(
                servers: targetServers,
                managedNames: managed[target] ?? [],
                preserveUnmanaged: preserveUnmanaged
            )
            updated[target] = Set(targetServers.map(\.name))
        }

        try? store.saveManagedMCPNames(updated)
    }

    /// 读取 ~/.claude.json
    func readClaudeJson() -> [String: Any]? {
        guard let url = CLITargetPaths.mcpFile(for: .claude),
            let data = try? Data(contentsOf: url),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return nil
        }
        return json
    }

    /// 将 AnyCodable 值转换为 TOML 格式字符串
    private func anyCodableToToml(_ value: AnyCodable) -> String {
        if let str = value.stringValue {
            return str.tomlQuoted
        }
        if let bool = value.value as? Bool {
            return bool ? "true" : "false"
        }
        if let num = value.value as? Int {
            return String(num)
        }
        if let num = value.value as? Double {
            return String(num)
        }
        if let dict = value.value as? [String: Any] {
            let items = dict.map { k, v in
                "\(k) = \(anyCodableToToml(AnyCodable(v)))"
            }.joined(separator: ", ")
            return "{ \(items) }"
        }
        let arr = value.arrayValue
        if !arr.isEmpty {
            let items = arr.map { anyCodableToToml($0) }.joined(separator: ", ")
            return "[\(items)]"
        }
        return String(describing: value.value).tomlQuoted
    }

    /// 将 serverConfig 渲染为 TOML 表体文本（供 Codex 表单展示/编辑）
    /// 常用字段（command / args / env / type / url）优先排序，其余按键名字典序。
    func renderTomlBody(_ config: [String: AnyCodable]) -> String {
        let preferred = ["command", "args", "env", "type", "url"]
        let keys = config.keys.sorted { a, b in
            let ai = preferred.firstIndex(of: a) ?? Int.max
            let bi = preferred.firstIndex(of: b) ?? Int.max
            if ai != bi { return ai < bi }
            return a < b
        }
        return keys.map { key in
            "\(key) = \(anyCodableToToml(config[key]!))"
        }.joined(separator: "\n")
    }

    /// 解析用户在 Codex 表单中输入的 TOML 文本
    /// 支持两种写法：
    ///   1. 仅表体：command = "npx" / args = ["-y", "server"] / env = { KEY = "v" }
    ///   2. 完整表：[mcp_servers.<name>] 表头 + 表体（表头名称可用于自动填充）
    /// 返回 nil 表示无法解析出任何有效内容。
    func parseCodexMcpToml(_ text: String) -> (name: String?, config: [String: AnyCodable])? {
        let (header, values) = TomlValueParser.parseTable(text)
        guard !values.isEmpty || header != nil else { return nil }

        var config: [String: AnyCodable] = [:]
        for (key, value) in values {
            config[key] = AnyCodable(value)
        }

        var name: String? = nil
        if let header = header, header.hasPrefix("mcp_servers.") {
            name = String(header.dropFirst("mcp_servers.".count))
        }
        return (name, config)
    }

    // MARK: - 导入

    /// 从指定 CLI 的现有配置导入 MCP
    @discardableResult
    func importFromTarget(_ target: AppTarget) -> Int {
        guard let writer = MCPWriterFactory.writer(for: target) else { return 0 }
        let imported = writer.importServers()
        var count = 0

        for server in imported {
            if let idx = servers.firstIndex(where: { $0.name == server.name }) {
                servers[idx].apps.insert(target)
                continue
            }
            guard validateConfig(server.serverConfig) == nil else { continue }
            servers.append(server)
            count += 1
        }

        if count > 0 || imported.count > 0 {
            try? persistData()
        }
        return count
    }

    /// 从 ~/.claude.json 导入 MCP
    @discardableResult
    func importFromClaude() -> Int {
        importFromTarget(.claude)
    }

    /// 从 ~/.codex/config.toml 导入 MCP
    @discardableResult
    func importFromCodex() -> Int {
        importFromTarget(.codex)
    }
}
