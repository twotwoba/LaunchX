import XCTest

@testable import LaunchX

/// AI 翻译模型配置:默认模型与 chat completions 请求字段(不发真实网络请求)
final class AIModelConfigTests: XCTestCase {
    // MARK: - 默认模型

    func testDefaultModelIsGPT6Luna() {
        XCTAssertEqual(AIModelConfig.defaultModel, "gpt-6-luna")
        XCTAssertEqual(AIModelConfig(name: "OpenAI").model, "gpt-6-luna")
        XCTAssertTrue(AIModelConfig.commonModels.contains(AIModelConfig.defaultModel))
    }

    func testCommonModelsLeaveOutRetiredModels() {
        for model in ["gpt-4o", "gpt-4o-mini", "gpt-4-turbo", "gpt-4", "gpt-3.5-turbo"] {
            XCTAssertFalse(AIModelConfig.commonModels.contains(model), model)
        }
    }

    // MARK: - 请求字段

    func testDefaultConfigSendsMaxCompletionTokensWithoutTemperature() {
        let fields = AIModelConfig(name: "OpenAI").chatLimitFields(temperature: 0.3, maxTokens: 2000)
        XCTAssertEqual(fields["max_completion_tokens"] as? Int, 2000)
        XCTAssertNil(fields["max_tokens"])
        XCTAssertNil(fields["temperature"])
    }

    func testOpenAIReasoningModelNames() {
        for model in ["gpt-6-luna", "gpt-6.1-terra", "GPT-6.2-Sol", "gpt-5-mini", "o3", "o4-mini"] {
            XCTAssertTrue(AIModelConfig(name: "OpenAI", model: model).usesOpenAIReasoningParameters, model)
        }
        for model in ["gpt-4o-mini", "gpt-4.1", "gpt-4o"] {
            XCTAssertFalse(AIModelConfig(name: "OpenAI", model: model).usesOpenAIReasoningParameters, model)
        }
    }

    func testOpenAIBaseURLWithTrailingSlashAndSpaces() {
        let config = AIModelConfig(name: "OpenAI", model: "gpt-6-luna", baseURL: " https://api.openai.com/v1/ ")
        XCTAssertTrue(config.usesOpenAIReasoningParameters)
    }

    func testOlderOpenAIModelKeepsMaxTokensAndTemperature() {
        let config = AIModelConfig(name: "OpenAI", model: "gpt-4o-mini")
        let fields = config.chatLimitFields(temperature: 0.3, maxTokens: 2000)
        XCTAssertEqual(fields["max_tokens"] as? Int, 2000)
        XCTAssertEqual(fields["temperature"] as? Double, 0.3)
        XCTAssertNil(fields["max_completion_tokens"])
    }

    func testOtherEndpointsKeepMaxTokensAndTemperature() {
        // An OpenAI-compatible endpoint keeps the fields it had, whatever the model is called.
        for model in ["deepseek-chat", "gpt-6-luna"] {
            let config = AIModelConfig(
                name: "Custom", provider: .custom, model: model, baseURL: "https://api.deepseek.com/v1")
            XCTAssertFalse(config.usesOpenAIReasoningParameters, model)
            let fields = config.chatLimitFields(temperature: 0.3, maxTokens: 2000)
            XCTAssertEqual(fields["max_tokens"] as? Int, 2000, model)
            XCTAssertEqual(fields["temperature"] as? Double, 0.3, model)
            XCTAssertNil(fields["max_completion_tokens"], model)
        }
    }

    // MARK: - 连接校验

    func testConnectionCheckLimit() {
        let luna = AIModelConfig(name: "OpenAI")
        XCTAssertEqual(luna.connectionCheckMaxTokens, 16)
        let lunaFields = luna.chatLimitFields(temperature: nil, maxTokens: luna.connectionCheckMaxTokens)
        XCTAssertEqual(lunaFields["max_completion_tokens"] as? Int, 16)
        XCTAssertNil(lunaFields["max_tokens"])
        XCTAssertNil(lunaFields["temperature"])

        let older = AIModelConfig(name: "OpenAI", model: "gpt-4o-mini")
        XCTAssertEqual(older.connectionCheckMaxTokens, 1)
        let olderFields = older.chatLimitFields(temperature: nil, maxTokens: older.connectionCheckMaxTokens)
        XCTAssertEqual(olderFields["max_tokens"] as? Int, 1)
        XCTAssertNil(olderFields["temperature"])
    }
}
