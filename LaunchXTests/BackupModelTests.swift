import XCTest

@testable import LaunchX

/// 备份模型与备份设置的编解码 / 版本兼容测试
final class BackupModelTests: XCTestCase {

    // MARK: - Fixtures

    private func makeModel() -> BackupModel {
        BackupModel(
            metadata: .init(
                version: "4.0",
                exportDate: Date(timeIntervalSinceReferenceDate: 700_000_000),
                appVersion: "9.9.9",
                deviceName: "TestDevice"
            ),
            generalSettings: GeneralSettingsBackup(
                windowMode: "simple",
                liquidGlassEnabled: false,
                hideStatusBarIcon: true,
                hyperKeyEnabled: true,
                quoteSwapEnabled: false,
                panelOpacity: 0.42,
                mainHotKey: MainHotKeyBackup(
                    useDoubleTap: false, doubleTapModifier: nil, keyCode: 49, modifiers: 2048)
            ),
            searchSettings: SearchSettingsBackup(
                config: SearchConfig(
                    documentScopes: ["/tmp"],
                    appScopes: ["/Applications"],
                    excludedPaths: [],
                    excludedExtensions: [".log"],
                    excludedFolderNames: ["node_modules"],
                    excludedApps: []
                ),
                systemSettingsSearchEnabled: false
            ),
            toolsBackup: nil,
            diskWriteSettings: .default,
            clipboardSettings: ClipboardSettings.load(),
            snippetSettings: SnippetSettings.load(),
            snippets: [],
            aiTranslateSettings: AITranslateSettings.load(),
            bookmarkSettings: BookmarkSettings.load(),
            twoFactorAuthSettings: TwoFactorAuthSettings.load(),
            terminalSettings: TerminalSettings.load(),
            remindersSettings: RemindersSettings.load(),
            currencySettings: CurrencySettings(isEnabled: false, defaultTargetCode: "USD"),
            calculatorSettings: CalculatorSettings(angleUnit: .degrees),
            claudeCodeSwitcherSettings: ClaudeCodeSwitcherSettings.load(),
            claudeProviders: [],
            mcpServers: [],
            aiTargetSwitcherSettings: [
                "claude": AITargetSwitcherSettings(
                    isEnabled: false, alias: "ccx", hotKeyCode: 11, hotKeyModifiers: 22)
            ],
            contextPrompts: [],
            skills: [],
            skillRepos: [],
            managedMcpNames: ["claude": ["a", "b"]]
        )
    }

    private func encode(_ model: BackupModel) throws -> Data {
        try BackupModel.makeEncoder().encode(model)
    }

    // MARK: - 往返

    func testEncodeDecodeRoundTrip() throws {
        let model = makeModel()
        let decoded = try BackupModel.makeDecoder().decode(BackupModel.self, from: encode(model))

        XCTAssertEqual(decoded.metadata.version, "4.0")
        XCTAssertEqual(decoded.metadata.exportDate, model.metadata.exportDate)
        XCTAssertEqual(decoded.generalSettings?.windowMode, "simple")
        XCTAssertEqual(decoded.generalSettings?.mainHotKey.keyCode, 49)
        XCTAssertEqual(decoded.generalSettings?.panelOpacity, 0.42)
        XCTAssertEqual(decoded.searchSettings?.systemSettingsSearchEnabled, false)
        XCTAssertEqual(decoded.searchSettings?.config?.documentScopes, ["/tmp"])
        XCTAssertEqual(decoded.currencySettings?.defaultTargetCode, "USD")
        XCTAssertEqual(decoded.calculatorSettings?.angleUnit, .degrees)
        XCTAssertEqual(decoded.managedMcpNames?["claude"], ["a", "b"])
        XCTAssertEqual(decoded.aiTargetSwitcherSettings?["claude"]?.alias, "ccx")
    }

    // MARK: - 版本兼容

    func testLegacyV3FileDecodesWithoutNewFields() throws {
        var json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encode(makeModel())) as? [String: Any])

        for key in [
            "generalSettings", "searchSettings", "toolsBackup", "diskWriteSettings",
            "currencySettings", "calculatorSettings", "managedMcpNames",
        ] {
            json.removeValue(forKey: key)
        }
        var metadata = try XCTUnwrap(json["metadata"] as? [String: Any])
        metadata["version"] = "3.0"
        json["metadata"] = metadata

        let data = try JSONSerialization.data(withJSONObject: json)
        let decoded = try BackupModel.makeDecoder().decode(BackupModel.self, from: data)

        XCTAssertNil(decoded.generalSettings)
        XCTAssertNil(decoded.searchSettings)
        XCTAssertNil(decoded.toolsBackup)
        XCTAssertNil(decoded.diskWriteSettings)
        XCTAssertNil(decoded.currencySettings)
        XCTAssertNil(decoded.calculatorSettings)
        XCTAssertNil(decoded.managedMcpNames)
        XCTAssertEqual(decoded.metadata.version, "3.0")
        XCTAssertEqual(decoded.remindersSettings.isEnabled, RemindersSettings.load().isEnabled)
    }

    func testUnsupportedVersionsAreRejected() throws {
        for version in ["1.1", "5.0"] {
            var json = try XCTUnwrap(
                JSONSerialization.jsonObject(with: encode(makeModel())) as? [String: Any])
            var metadata = try XCTUnwrap(json["metadata"] as? [String: Any])
            metadata["version"] = version
            json["metadata"] = metadata

            let data = try JSONSerialization.data(withJSONObject: json)
            XCTAssertThrowsError(
                try BackupModel.makeDecoder().decode(BackupModel.self, from: data),
                "版本 \(version) 应被拒绝"
            ) { error in
                XCTAssertTrue(error is BackupModel.UnsupportedVersionError)
            }
        }
    }

    func testDecoderAcceptsLegacyNumericDates() throws {
        var json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encode(makeModel())) as? [String: Any])
        var metadata = try XCTUnwrap(json["metadata"] as? [String: Any])
        // v2/v3 使用 Date 默认编码（参考时间秒数）
        metadata["exportDate"] = 700_000_000.0
        json["metadata"] = metadata

        let data = try JSONSerialization.data(withJSONObject: json)
        let decoded = try BackupModel.makeDecoder().decode(BackupModel.self, from: data)

        XCTAssertEqual(decoded.metadata.exportDate, Date(timeIntervalSinceReferenceDate: 700_000_000))
    }

    // MARK: - 工具管理备份

    func testToolsConfigBackupDoesNotReinjectDefaults() throws {
        let suiteName = "BackupModelTests.tools"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)

        var config = ToolsConfig()
        config.tools = [
            ToolItem.webLink(name: "Only", url: "https://example.com/search?q={query}")
        ]

        let backup = ToolsConfigBackup(
            config: config,
            flags: .init(
                migrated: true,
                defaultWebLinksAdded: true,
                defaultUtilitiesAdded: true,
                defaultSystemCommandsAdded: true,
                coreAppsAdded: true
            )
        )
        backup.write(to: defaults)

        let reloaded = ToolsConfig.load(from: defaults)
        XCTAssertEqual(reloaded.tools.count, 1, "默认网页直达/工具/系统命令不应被重新注入")

        defaults.removePersistentDomain(forName: suiteName)
    }

    // MARK: - 通用设置备份

    func testGeneralSettingsRoundTrip() throws {
        let suiteName = "BackupModelTests.general"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)

        defaults.set("simple", forKey: "defaultWindowMode")
        defaults.set(false, forKey: "enableLiquidGlass")
        defaults.set(true, forKey: "hideStatusBarIcon")
        defaults.set(true, forKey: "keyRemapHyperKey")
        defaults.set(49, forKey: "hotKeyKeyCode")
        defaults.set(2048, forKey: "hotKeyModifiers")
        defaults.set(0.42, forKey: "panelGlassOpacity")

        let snapshot = GeneralSettingsBackup.read(from: defaults)
        XCTAssertEqual(snapshot.windowMode, "simple")
        XCTAssertEqual(snapshot.mainHotKey.keyCode, 49)
        XCTAssertEqual(snapshot.panelOpacity, 0.42, accuracy: 0.0001)

        defaults.removePersistentDomain(forName: suiteName)
        snapshot.write(to: defaults)

        let restored = GeneralSettingsBackup.read(from: defaults)
        XCTAssertEqual(restored.windowMode, "simple")
        XCTAssertEqual(restored.liquidGlassEnabled, false)
        XCTAssertEqual(restored.hideStatusBarIcon, true)
        XCTAssertEqual(restored.mainHotKey.keyCode, 49)
        XCTAssertEqual(restored.mainHotKey.modifiers, 2048)
        XCTAssertEqual(restored.panelOpacity, 0.42, accuracy: 0.0001)

        defaults.removePersistentDomain(forName: suiteName)
    }

    /// v0.6.15 之前的备份没有 panelOpacity 字段，解码回落默认值且不报错
    func testGeneralSettingsLegacyJSONDecodesWithDefaultOpacity() throws {
        let legacyJSON = """
        {
          "windowMode": "full",
          "liquidGlassEnabled": true,
          "hideStatusBarIcon": false,
          "hyperKeyEnabled": false,
          "quoteSwapEnabled": false,
          "mainHotKey": {
            "useDoubleTap": true, "doubleTapModifier": "command",
            "keyCode": 49, "modifiers": 1048576
          }
        }
        """
        let decoded = try BackupModel.makeDecoder().decode(
            GeneralSettingsBackup.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.panelOpacity, PanelGlassStyle.defaultOpacity)
    }

    func testMainHotKeyBackupWritesExplicitZeroWhenUnset() throws {
        let suiteName = "BackupModelTests.hotkey"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)

        MainHotKeyBackup(
            useDoubleTap: false, doubleTapModifier: nil, keyCode: 0, modifiers: 0
        ).write(to: defaults)

        // 显式写 0，用于区分「从未配置过」（HotKeyService 会回填默认快捷键）
        XCTAssertEqual(defaults.object(forKey: "hotKeyKeyCode") as? Int, 0)

        defaults.removePersistentDomain(forName: suiteName)
    }
}
