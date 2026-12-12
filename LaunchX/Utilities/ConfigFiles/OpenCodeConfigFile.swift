import Foundation

/// OpenCode 配置读写（provider / MCP 共用）
enum OpenCodeConfigFile {
    static func read(_ url: URL) throws -> [String: Any] {
        guard let text = ConfigFileIO.readText(url) else { return [:] }

        if url.pathExtension.lowercased() == "jsonc" {
            guard let object = JSONC.parseObject(text) else {
                throw ProviderConfigError.invalidConfig("OpenCode", "无法解析 \(url.lastPathComponent)（JSONC 语法错误）")
            }
            return object
        }

        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProviderConfigError.invalidConfig("OpenCode", "无法解析 \(url.lastPathComponent)（JSON 语法错误）")
        }
        return object
    }

    static func write(_ root: [String: Any], to url: URL) throws {
        try ConfigFileIO.writeJSONObject(root, to: url)
    }
}
