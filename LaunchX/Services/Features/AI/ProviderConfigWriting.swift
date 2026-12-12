import Foundation

enum ProviderConfigError: LocalizedError {
    case missingField(String)
    case unsupportedWireAPI(AppTarget, ProviderWireAPI)
    case unsupportedConfigVersion(String)
    case invalidConfig(String, String)

    var errorDescription: String? {
        switch self {
        case .missingField(let field):
            return "Provider 缺少必填字段：\(field)"
        case .unsupportedWireAPI(let target, let wire):
            return "\(target.displayName) 不支持 \(wire.displayName)"
        case .unsupportedConfigVersion(let message):
            return message
        case .invalidConfig(let target, let message):
            return "\(target) 配置无效：\(message)"
        }
    }
}

/// 将统一 Provider 写入各 CLI 原生配置
protocol ProviderConfigWriting {
    var target: AppTarget { get }
    func apply(_ provider: ClaudeProvider) throws
    func remove(_ provider: ClaudeProvider) throws
    func currentProviderIdentifier() -> String?
}

extension ProviderConfigWriting {
    func currentProviderIdentifier() -> String? { nil }
}

enum ProviderWriterFactory {
    static func writer(for target: AppTarget) -> (any ProviderConfigWriting)? {
        switch target {
        case .claude: return ClaudeProviderWriter()
        case .codex: return CodexProviderWriter()
        case .opencode: return OpenCodeProviderWriter()
        case .grok: return GrokProviderWriter()
        case .hermes: return HermesProviderWriter()
        case .pi: return PiProviderWriter()
        }
    }

    static func allWriters() -> [any ProviderConfigWriting] {
        AppTarget.allCases.compactMap { writer(for: $0) }
    }
}

/// 归一化后的写入值
struct ProviderConfigValues {
    let providerID: String
    let name: String
    let baseURL: String?
    let apiKey: String?
    let model: String?
    let models: [String]
    let wireAPI: ProviderWireAPI
    let contextWindow: Int
    let maxTokens: Int

    init(_ provider: ClaudeProvider) {
        providerID = provider.providerID
        name = provider.name
        baseURL = provider.baseUrl?.trimmingCharacters(in: .whitespacesAndNewlines)
        apiKey = provider.apiKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        model = provider.model?.trimmingCharacters(in: .whitespacesAndNewlines)
        models = provider.allModels
        wireAPI = provider.wireAPI
        contextWindow = provider.contextWindow ?? 200_000
        maxTokens = provider.maxTokens ?? 8_192
    }

    func requireBaseURL() throws -> String {
        guard let baseURL, !baseURL.isEmpty else {
            throw ProviderConfigError.missingField("Base URL")
        }
        return baseURL
    }

    func requireModel() throws -> String {
        guard let model, !model.isEmpty else {
            throw ProviderConfigError.missingField("Model")
        }
        return model
    }
}
