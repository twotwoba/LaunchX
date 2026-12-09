import Foundation

/// 扫描并解析 macOS 系统设置面板，生成可搜索索引。
///
/// 全部解析都是防御式的：任何 appex / plist 解析失败只跳过该项，不影响整体索引。
enum SystemSettingsIndexer {
    /// 设置面板扩展所在目录（macOS 13+ 的 ExtensionKit 扩展）
    static let extensionRoots = ["/System/Library/ExtensionKit/Extensions"]

    /// macOS 26 为 com.apple.Settings.extension.ui，旧版本为 com.apple.Settings.extension，
    /// 因此按前缀判定，不写死具体值
    private static let extensionPointPrefix = "com.apple.Settings.extension"

    /// 只合并中文与英文词库：界面为中文，同时保证英文关键词可命中
    private static let keywordLocalizations = ["zh_CN", "en"]

    private static let urlScheme = "x-apple.systempreferences"

    // MARK: - 词库行

    struct SearchTermsRow: Equatable {
        let anchor: String
        let title: String
        let keywords: [String]
        let aliases: [String]  // 其他语言的同项标题（如英文名）
    }

    // MARK: - 构建索引

    static func buildIndex(
        roots: [String] = extensionRoots,
        osBuild: String = ProcessInfo.processInfo.operatingSystemVersionString,
        localeKey: String = currentLocaleKey()
    ) -> SystemSettingsIndexPayload {
        var panes: [SystemSettingsPane] = []
        var indexEntries: [SystemSettingsEntry] = []
        var seenBundleIDs = Set<String>()

        for root in roots {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: root) else {
                continue
            }

            for name in names.sorted() where name.hasSuffix(".appex") {
                let bundleURL = URL(fileURLWithPath: root).appendingPathComponent(
                    name, isDirectory: true)
                let infoURL = bundleURL.appendingPathComponent("Contents/Info.plist")

                guard let info = plistDictionary(at: infoURL),
                    isSettingsExtension(info),
                    let bundleID = info["CFBundleIdentifier"] as? String,
                    !bundleID.isEmpty,
                    seenBundleIDs.insert(bundleID).inserted
                else { continue }

                let attributes = settingsAttributes(from: info)
                let pane = SystemSettingsPane(
                    bundleID: bundleID,
                    legacyBundleID: attributes?["legacyBundleIdentifier"] as? String,
                    bundlePath: bundleURL.path,
                    title: localizedPaneName(
                        bundleURL: bundleURL, info: info, fallback: name),
                    symbolName: symbolName(from: info)
                )
                panes.append(pane)

                let rows = searchTermsRows(
                    bundleURL: bundleURL,
                    baseName: attributes?["searchTermsFileName"] as? String
                )
                let englishTitle =
                    (info["CFBundleDisplayName"] as? String)
                    ?? cleanedDisplayName(name)
                indexEntries.append(
                    contentsOf: entries(for: pane, rows: rows, englishTitle: englishTitle))
            }
        }

        panes.sort { $0.bundleID < $1.bundleID }
        indexEntries.sort {
            ($0.paneID, $0.title) < ($1.paneID, $1.title)
        }

        return SystemSettingsIndexPayload(
            schemaVersion: SystemSettingsIndexPayload.currentSchemaVersion,
            osBuild: osBuild,
            localeKey: localeKey,
            panes: panes,
            entries: indexEntries
        )
    }

    /// 面板级 + 子项级入口
    static func entries(
        for pane: SystemSettingsPane,
        rows: [SearchTermsRow],
        englishTitle: String
    ) -> [SystemSettingsEntry] {
        var result: [SystemSettingsEntry] = []

        // 面板级：聚合全部子项关键词，搜「共享」时直接命中「共享」面板本身
        let bundleName = cleanedDisplayName(
            URL(fileURLWithPath: pane.bundlePath).lastPathComponent
        ).lowercased()

        var paneKeywords = Set<String>()
        paneKeywords.insert(pane.title.lowercased())
        paneKeywords.insert(englishTitle.lowercased())
        paneKeywords.insert(bundleName)
        for row in rows {
            paneKeywords.formUnion(row.keywords)
        }

        // 英文面板名 / 目录名作为别名，供「bluetooth」「wifi」这类精确英文查询优先命中
        var paneAliases = Set<String>()
        paneAliases.insert(englishTitle.lowercased())
        paneAliases.insert(bundleName)
        paneAliases.remove(pane.title.lowercased())

        result.append(
            SystemSettingsEntry(
                paneID: pane.bundleID,
                paneTitle: pane.title,
                anchor: nil,
                title: pane.title,
                keywords: dedupedKeywords(paneKeywords),
                aliases: dedupedKeywords(paneAliases),
                primaryURL: deepLink(bundleID: pane.bundleID, anchor: nil),
                fallbackURL: pane.legacyBundleID.map {
                    deepLink(bundleID: $0, anchor: nil)
                }
            ))

        // 子项级：锚点深链。旧 bundle id + 锚点是系统长期支持的形态，优先使用
        var seenTitles = Set<String>()
        for row in rows {
            let title = row.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, title != pane.title else { continue }
            guard seenTitles.insert(title).inserted else { continue }

            let (primary, fallback) = anchoredURLs(pane: pane, anchor: row.anchor)
            result.append(
                SystemSettingsEntry(
                    paneID: pane.bundleID,
                    paneTitle: pane.title,
                    anchor: row.anchor,
                    title: title,
                    keywords: dedupedKeywords(Set(row.keywords)),
                    aliases: dedupedKeywords(Set(row.aliases)),
                    primaryURL: primary,
                    fallbackURL: fallback
                ))
        }

        return result
    }

    // MARK: - 深链

    static func deepLink(bundleID: String, anchor: String?) -> String {
        guard let anchor, !anchor.isEmpty else { return "\(urlScheme):\(bundleID)" }
        return "\(urlScheme):\(bundleID)?\(anchor)"
    }

    static func anchoredURLs(
        pane: SystemSettingsPane,
        anchor: String
    ) -> (primary: String, fallback: String?) {
        if let legacy = pane.legacyBundleID, !legacy.isEmpty {
            return (
                deepLink(bundleID: legacy, anchor: anchor),
                deepLink(bundleID: pane.bundleID, anchor: anchor)
            )
        }
        return (deepLink(bundleID: pane.bundleID, anchor: anchor), nil)
    }

    // MARK: - Info.plist

    static func isSettingsExtension(_ info: [String: Any]) -> Bool {
        let attributes = info["EXAppExtensionAttributes"] as? [String: Any]
        let extensionPoint =
            attributes?["EXExtensionPointIdentifier"] as? String
            ?? (info["NSExtension"] as? [String: Any])?["NSExtensionPointIdentifier"] as? String
        return extensionPoint?.hasPrefix(extensionPointPrefix) == true
    }

    static func settingsAttributes(from info: [String: Any]) -> [String: Any]? {
        (info["EXAppExtensionAttributes"] as? [String: Any])?[
            "SettingsExtensionAttributes"] as? [String: Any]
    }

    static func symbolName(from info: [String: Any]) -> String? {
        guard let icons = info["CFBundleIcons"] as? [String: Any],
            let configuration = icons["ISGraphicIconConfiguration"] as? [String: Any],
            let name = configuration["ISSymbolName"] as? String,
            !name.isEmpty
        else { return nil }
        return name
    }

    // MARK: - 本地化面板名

    /// 四级回退：InfoPlist.loctable → Bundle 本地化 → CFBundleDisplayName → 目录名
    ///
    /// 先查 loctable：`Bundle.localizedInfoDictionary` 在系统语言为 zh-Hans-001 这类
    /// 区域变体时会退回英文，而 loctable 里明确有 zh_CN 条目，优先取它才能与应用的中文界面对齐。
    static func localizedPaneName(
        bundleURL: URL,
        info: [String: Any],
        fallback: String
    ) -> String {
        if let name = localizedNameFromLoctable(bundleURL: bundleURL) {
            return cleanedDisplayName(name)
        }
        if let bundle = Bundle(url: bundleURL),
            let name = bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String,
            !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            return cleanedDisplayName(name)
        }
        if let name = info["CFBundleDisplayName"] as? String, !name.isEmpty {
            return cleanedDisplayName(name)
        }
        return cleanedDisplayName(fallback)
    }

    /// InfoPlist.loctable 是 `{ locale: { key: value } }` 形式的编译后 plist
    static func localizedNameFromLoctable(
        bundleURL: URL,
        locales: [String] = localeCandidates()
    ) -> String? {
        let url = bundleURL.appendingPathComponent("Contents/Resources/InfoPlist.loctable")
        guard let root = plistDictionary(at: url) else { return nil }

        for locale in locales {
            guard let table = root[locale] as? [String: Any],
                let name = table["CFBundleDisplayName"] as? String
            else { continue }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    static func localeCandidates(
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> [String] {
        var candidates: [String] = []

        // 只取首选语言：次选语言（常见为 en-US）会先于 zh_CN 命中，导致中文界面下出现英文面板名
        if let primary = preferredLanguages.first {
            let normalized = primary.replacingOccurrences(of: "-", with: "_")
            candidates.append(normalized)
            let components = normalized.split(separator: "_")
            if let languageCode = components.first {
                candidates.append(String(languageCode))
                if components.count >= 2 {
                    candidates.append("\(components[0])_\(components[1])")
                }
            }
        }
        candidates.append(contentsOf: keywordLocalizations)

        var seen = Set<String>()
        return candidates.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// 内部面板会出现 CoverageSettingPane_macOS 这类原始名，做最小清理
    static func cleanedDisplayName(_ raw: String) -> String {
        var name = raw.replacingOccurrences(of: ".appex", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        name = name.replacingOccurrences(of: "_", with: " ")
        for suffix in [" macOS", " Setting Pane", "SettingPane", " Settings Extension", "SettingsExtension", " Extension"] {
            if name.lowercased().hasSuffix(suffix.lowercased()) {
                name = String(name.dropLast(suffix.count))
            }
        }
        return name.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - 搜索词库

    /// 读取 <locale>.lproj/<base>.searchTerms，中文词库作为展示标题，
    /// 其他语言（英文）的同锚点标题与关键词并入关键词表
    static func searchTermsRows(bundleURL: URL, baseName: String?) -> [SearchTermsRow] {
        guard let baseName, !baseName.isEmpty else { return [] }

        let resources = bundleURL.appendingPathComponent("Contents/Resources", isDirectory: true)
        let parsedByLocalization: [(localization: String, rows: [SearchTermsRow])] =
            keywordLocalizations.map { localization in
                let url = resources
                    .appendingPathComponent("\(localization).lproj")
                    .appendingPathComponent("\(baseName).searchTerms")
                return (localization, parseSearchTerms(url: url))
            }

        guard
            let primary = parsedByLocalization.first(where: { !$0.rows.isEmpty })
        else { return [] }

        var extraKeywords: [String: Set<String>] = [:]
        var extraAliases: [String: Set<String>] = [:]
        for (localization, rows) in parsedByLocalization
        where localization != primary.localization {
            for row in rows {
                extraKeywords[row.anchor, default: []].formUnion(row.keywords)
                extraAliases[row.anchor, default: []].insert(row.title.lowercased())
            }
        }

        return primary.rows.map { row in
            var keywords = row.keywords
            var seenKeywords = Set(keywords)
            for extra in extraKeywords[row.anchor] ?? [] where seenKeywords.insert(extra).inserted {
                keywords.append(extra)
            }

            var aliases = row.aliases
            var seenAliases = Set(aliases)
            for alias in extraAliases[row.anchor] ?? []
            where alias != row.title.lowercased() && seenAliases.insert(alias).inserted {
                aliases.append(alias)
            }

            return SearchTermsRow(
                anchor: row.anchor, title: row.title, keywords: keywords, aliases: aliases)
        }
    }

    static func parseSearchTerms(url: URL) -> [SearchTermsRow] {
        guard let root = plistDictionary(at: url) else { return [] }

        var rows: [SearchTermsRow] = []
        for (anchor, value) in root {
            guard let section = value as? [String: Any],
                let strings = section["localizableStrings"] as? [[String: Any]]
            else { continue }

            for item in strings {
                guard let title = item["title"] as? String else { continue }
                let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                rows.append(
                    SearchTermsRow(
                        anchor: anchor,
                        title: trimmed,
                        keywords: keywords(from: item["index"] as? String),
                        aliases: []
                    ))
            }
        }

        return rows.sorted { ($0.anchor, $0.title) < ($1.anchor, $1.title) }
    }

    static func keywords(from index: String?) -> [String] {
        guard let index else { return [] }

        var seen = Set<String>()
        var result: [String] = []
        for part in index.split(separator: ",") {
            let keyword = part.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !keyword.isEmpty, seen.insert(keyword).inserted else { continue }
            result.append(keyword)
        }
        return result
    }

    // MARK: - 工具

    static func plistDictionary(at url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil))
            as? [String: Any]
    }

    static func dedupedKeywords(_ keywords: Set<String>) -> [String] {
        keywords.filter { !$0.isEmpty }.sorted()
    }

    static func currentLocaleKey() -> String {
        Locale.preferredLanguages.prefix(2).joined(separator: ",")
    }
}
