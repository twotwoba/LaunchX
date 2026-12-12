import XCTest
@testable import LaunchX

final class ProviderModelCompatTests: XCTestCase {
    private func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    func testLegacyProviderDecodesAppsAndCurrentState() throws {
        let json = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "name": "Legacy",
          "settingsConfig": {
            "ANTHROPIC_BASE_URL": "https://api.example.com",
            "ANTHROPIC_AUTH_TOKEN": "sk-legacy"
          },
          "category": "third_party",
          "isCurrent": true,
          "createdAt": "2026-01-01T00:00:00Z",
          "sortIndex": 0
        }
        """
        let provider = try decoder().decode(ClaudeProvider.self, from: Data(json.utf8))

        XCTAssertEqual(provider.apps, [.claude])
        XCTAssertEqual(provider.currentApps, [.claude])
        XCTAssertEqual(provider.wireAPI, .anthropicMessages)
        XCTAssertEqual(provider.baseUrl, "https://api.example.com")
        XCTAssertEqual(provider.apiKey, "sk-legacy")
    }

    func testLegacyCodexProviderInfersResponsesWireAPI() throws {
        let json = """
        {
          "id": "22222222-2222-2222-2222-222222222222",
          "name": "Codex Legacy",
          "settingsConfig": {
            "CODEX_BASE_URL": "https://codex.example.com",
            "CODEX_API_KEY": "sk-codex"
          },
          "category": "third_party",
          "isCurrent": false,
          "createdAt": "2026-01-01T00:00:00Z",
          "sortIndex": 0,
          "apps": ["codex"]
        }
        """
        let provider = try decoder().decode(ClaudeProvider.self, from: Data(json.utf8))

        XCTAssertEqual(provider.apps, [.codex])
        XCTAssertTrue(provider.currentApps.isEmpty)
        XCTAssertEqual(provider.wireAPI, .responses)
        XCTAssertEqual(provider.baseUrl, "https://codex.example.com")
        XCTAssertEqual(provider.apiKey, "sk-codex")
    }

    func testCurrentAppsEncodeKeepsLegacyIsCurrent() throws {
        let provider = ClaudeProvider(
            name: "Multi",
            apps: [.claude, .opencode],
            wireAPI: .anthropicMessages,
            currentApps: [.opencode]
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(provider)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertEqual(Set(json["currentApps"] as? [String] ?? []), ["opencode"])
        XCTAssertEqual(json["isCurrent"] as? Bool, true)
    }

    func testProviderIDIsStableAndPrefixed() {
        let id = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let provider = ClaudeProvider(id: id, name: "X")
        XCTAssertEqual(provider.providerID, "launchx-aaaaaaaa")
        XCTAssertEqual(provider.providerID, provider.providerID)
    }
}
