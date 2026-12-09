import XCTest

@testable import LaunchX

/// 系统设置索引的解析 / 深链 / 打分单元测试。
///
/// 只测纯函数；真实扫描仅做本机冒烟测试（扩展目录不存在时自动跳过），
/// 且**禁止**真实调用 `SystemSettingsLauncher.open` 打开系统设置。
final class SystemSettingsIndexerTests: XCTestCase {

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    // MARK: - 扩展点判定

    func testIsSettingsExtensionAcceptsUiAndNonUiExtensionPoint() {
        let modern: [String: Any] = [
            "EXAppExtensionAttributes": [
                "EXExtensionPointIdentifier": "com.apple.Settings.extension.ui"
            ]
        ]
        XCTAssertTrue(SystemSettingsIndexer.isSettingsExtension(modern))

        let legacy: [String: Any] = [
            "NSExtension": ["NSExtensionPointIdentifier": "com.apple.Settings.extension"]
        ]
        XCTAssertTrue(SystemSettingsIndexer.isSettingsExtension(legacy))

        let unrelated: [String: Any] = [
            "NSExtension": ["NSExtensionPointIdentifier": "com.apple.share-services"]
        ]
        XCTAssertFalse(SystemSettingsIndexer.isSettingsExtension(unrelated))

        XCTAssertFalse(SystemSettingsIndexer.isSettingsExtension([:]))
    }

    // MARK: - 词库解析

    func testParseSearchTermsSplitsKeywordsAndKeepsAnchor() throws {
        let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Services_PersonalFileSharing</key>
                <dict>
                    <key>localizableStrings</key>
                    <array>
                        <dict>
                            <key>title</key><string>文件共享</string>
                            <key>index</key><string>共享, share,  共享 , </string>
                        </dict>
                    </array>
                </dict>
            </dict>
            </plist>
            """

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString + ".searchTerms")
        try plist.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }

        let rows = SystemSettingsIndexer.parseSearchTerms(url: url)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.anchor, "Services_PersonalFileSharing")
        XCTAssertEqual(rows.first?.title, "文件共享")
        XCTAssertEqual(rows.first?.keywords, ["共享", "share"], "关键词应去空白、转小写并去重")
    }

    // MARK: - 深链

    func testAnchoredDeepLinkUsesLegacyBundleIdentifierAsPrimary() {
        let pane = SystemSettingsPane(
            bundleID: "com.apple.Sharing-Settings.extension",
            legacyBundleID: "com.apple.preferences.sharing",
            bundlePath: "/tmp/Sharing.appex",
            title: "共享",
            symbolName: nil
        )

        let urls = SystemSettingsIndexer.anchoredURLs(
            pane: pane, anchor: "Services_PersonalFileSharing")
        XCTAssertEqual(
            urls.primary,
            "x-apple.systempreferences:com.apple.preferences.sharing?Services_PersonalFileSharing")
        XCTAssertEqual(
            urls.fallback,
            "x-apple.systempreferences:com.apple.Sharing-Settings.extension?Services_PersonalFileSharing"
        )
    }

    func testPaneDeepLinkUsesBundleIdentifier() {
        XCTAssertEqual(
            SystemSettingsIndexer.deepLink(bundleID: "com.apple.BluetoothSettings", anchor: nil),
            "x-apple.systempreferences:com.apple.BluetoothSettings")
    }

    func testAnchoredDeepLinkWithoutLegacyIdentifierHasNoFallback() {
        let pane = SystemSettingsPane(
            bundleID: "com.apple.settings.PrivacySecurity.extension",
            legacyBundleID: nil,
            bundlePath: "/tmp/Privacy.appex",
            title: "隐私与安全性",
            symbolName: nil
        )

        let urls = SystemSettingsIndexer.anchoredURLs(pane: pane, anchor: "Privacy_Accessibility")
        XCTAssertEqual(
            urls.primary,
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
        )
        XCTAssertNil(urls.fallback)
    }

    // MARK: - 入口生成

    func testEntriesContainPaneLevelAndAnchoredRow() {
        let pane = SystemSettingsPane(
            bundleID: "com.apple.Sharing-Settings.extension",
            legacyBundleID: "com.apple.preferences.sharing",
            bundlePath: "/tmp/Sharing.appex",
            title: "共享",
            symbolName: nil
        )
        let rows = [
            SystemSettingsIndexer.SearchTermsRow(
                anchor: "Services_PersonalFileSharing",
                title: "文件共享",
                keywords: ["共享", "share"],
                aliases: ["file sharing"]
            )
        ]

        let entries = SystemSettingsIndexer.entries(for: pane, rows: rows, englishTitle: "Sharing")
        XCTAssertEqual(entries.count, 2, "面板级 + 子项级各一条")

        let paneEntry = entries[0]
        XCTAssertNil(paneEntry.anchor)
        XCTAssertEqual(paneEntry.title, "共享")
        XCTAssertTrue(paneEntry.keywords.contains("sharing"), "面板级应聚合英文面板名")
        XCTAssertTrue(paneEntry.keywords.contains("share"), "面板级应聚合子项关键词")
        XCTAssertTrue(paneEntry.aliases.contains("sharing"), "英文面板名应作为别名参与精确匹配")

        let rowEntry = entries[1]
        XCTAssertEqual(rowEntry.anchor, "Services_PersonalFileSharing")
        XCTAssertEqual(rowEntry.title, "文件共享")
        XCTAssertEqual(rowEntry.paneTitle, "共享")
    }

    // MARK: - 打分

    private func makeInput(
        title: String,
        aliases: [String] = [],
        keywords: [String] = [],
        isPane: Bool = false
    ) -> SystemSettingsSearchService.MatchInput {
        SystemSettingsSearchService.MatchInput(
            title: title, aliases: aliases, keywords: keywords, isPane: isPane)
    }

    func testMatchScorePrefersTitleOverKeywords() {
        let titleScore = SystemSettingsSearchService.matchScore(
            makeInput(title: "共享", keywords: ["share"]), query: "共享")
        let keywordScore = SystemSettingsSearchService.matchScore(
            makeInput(title: "蓝牙", keywords: ["共享"]), query: "共享")

        XCTAssertNotNil(titleScore)
        XCTAssertNotNil(keywordScore)
        XCTAssertGreaterThan(titleScore!, keywordScore!)
    }

    func testMatchScorePrefersExactEnglishAliasOverPaneKeywordAggregation() {
        // 面板「蓝牙」的英文名精确命中，应高于「共享」面板聚合出的 bluetooth 关键词
        let bluetoothPane = SystemSettingsSearchService.matchScore(
            makeInput(title: "蓝牙", aliases: ["Bluetooth"], keywords: ["bluetooth"], isPane: true),
            query: "bluetooth")
        let sharingPane = SystemSettingsSearchService.matchScore(
            makeInput(title: "共享", aliases: ["Sharing"], keywords: ["bluetooth"], isPane: true),
            query: "bluetooth")

        XCTAssertEqual(bluetoothPane, 96)
        XCTAssertEqual(sharingPane, 50)
        XCTAssertGreaterThan(bluetoothPane!, sharingPane!)
    }

    func testMatchScoreNormalizesPunctuationForEnglishNames() {
        // 「Wi‑Fi」使用 U+2011 连字符，输入 wifi 也应精确命中（去标点后标题命中 98）
        XCTAssertEqual(
            SystemSettingsSearchService.matchScore(
                makeInput(title: "Wi‑Fi", aliases: ["Wi‑Fi"], isPane: true), query: "wifi"),
            98)
        XCTAssertEqual(
            SystemSettingsSearchService.matchScore(
                makeInput(title: "Wi‑Fi", aliases: ["Wi‑Fi"], isPane: true), query: "Wi-Fi"),
            98)
    }

    func testRowKeywordOutranksPaneAggregatedKeyword() {
        let paneScore = SystemSettingsSearchService.matchScore(
            makeInput(title: "共享", keywords: ["ssh"], isPane: true), query: "ssh")
        let rowScore = SystemSettingsSearchService.matchScore(
            makeInput(title: "远程登录", keywords: ["ssh"]), query: "ssh")

        XCTAssertEqual(paneScore, 50)
        XCTAssertEqual(rowScore, 58)
        XCTAssertGreaterThan(rowScore!, paneScore!)
    }

    func testMatchScoreSupportsPinyin() {
        XCTAssertEqual(
            SystemSettingsSearchService.matchScore(makeInput(title: "共享"), query: "gongxiang"),
            44)
        XCTAssertEqual(
            SystemSettingsSearchService.matchScore(makeInput(title: "共享"), query: "gx"), 64)
        XCTAssertNil(
            SystemSettingsSearchService.matchScore(makeInput(title: "共享"), query: "zh"))
    }

    func testMatchScoreIgnoresSingleCharacterKeywordContainment() {
        // 单字符只允许关键词前缀命中，「近」不是「附近」的前缀，应不命中
        XCTAssertNil(
            SystemSettingsSearchService.matchScore(
                makeInput(title: "蓝牙", keywords: ["附近", "设备"]), query: "近"))
        XCTAssertEqual(
            SystemSettingsSearchService.matchScore(
                makeInput(title: "蓝牙", keywords: ["附近", "设备"]), query: "附"),
            46)
    }

    func testMatchScoreGatesSingleCharacterAliasAndPinyin() {
        // 英文别名的单字符前缀不参与匹配，避免输入第一个字母就刷出面板
        XCTAssertNil(
            SystemSettingsSearchService.matchScore(
                makeInput(title: "蓝牙", aliases: ["Bluetooth"], isPane: true), query: "b"))
        // 中文标题的单字符前缀仍然命中
        XCTAssertEqual(
            SystemSettingsSearchService.matchScore(makeInput(title: "共享"), query: "共"), 88)
        XCTAssertEqual(
            SystemSettingsSearchService.matchScore(
                makeInput(title: "蓝牙", aliases: ["Bluetooth"]), query: "bl"),
            80)
    }

    // MARK: - 本机冒烟

    func testLiveIndexContainsSharingPanel() throws {
        let sharingBundle = "/System/Library/ExtensionKit/Extensions/Sharing.appex"
        try XCTSkipUnless(
            FileManager.default.fileExists(atPath: sharingBundle),
            "本机不存在系统设置扩展目录，跳过冒烟测试")

        let payload = SystemSettingsIndexer.buildIndex()
        XCTAssertGreaterThanOrEqual(payload.panes.count, 10, "应扫描到系统设置面板")
        XCTAssertTrue(
            payload.panes.contains { $0.bundleID.contains("Sharing") }, "应包含「共享」面板")
        XCTAssertTrue(
            payload.entries.contains { $0.anchor == nil && $0.paneID.contains("Sharing") },
            "应生成共享面板的面板级入口")
        XCTAssertTrue(
            payload.entries.contains { $0.anchor != nil && $0.keywords.contains("共享") },
            "应解析出中文词库并生成子项入口")
    }
}
