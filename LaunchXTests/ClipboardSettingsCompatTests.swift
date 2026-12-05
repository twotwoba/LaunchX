import XCTest

@testable import LaunchX

final class ClipboardSettingsCompatTests: XCTestCase {

    /// 旧版本写下的设置 JSON 没有 pinHotKey* 字段，必须仍能解码，不能整体回退默认值。
    func testDecodesLegacySettingsWithoutPinHotKey() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        var settings = ClipboardSettings.default
        settings.alias = "legacy"
        settings.historyLimit = .limit800

        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: encoder.encode(settings)) as? [String: Any])
        object.removeValue(forKey: "pinHotKeyCode")
        object.removeValue(forKey: "pinHotKeyModifiers")

        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let decoded = try decoder.decode(ClipboardSettings.self, from: legacyData)

        XCTAssertEqual(decoded.alias, "legacy")
        XCTAssertEqual(decoded.historyLimit, .limit800)
        XCTAssertNil(decoded.pinHotKeyCode)
        XCTAssertNil(decoded.pinHotKeyModifiers)
    }

    func testPinHotKeyRoundTrips() throws {
        var settings = ClipboardSettings.default
        settings.pinHotKeyCode = 35
        settings.pinHotKeyModifiers = 4_096

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(ClipboardSettings.self, from: data)

        XCTAssertEqual(decoded.pinHotKeyCode, 35)
        XCTAssertEqual(decoded.pinHotKeyModifiers, 4_096)
    }
}
