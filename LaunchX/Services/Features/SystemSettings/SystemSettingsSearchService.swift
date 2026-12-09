import AppKit

/// 系统设置搜索服务：持有内存索引、检索打分、图标缓存与索引持久化。
///
/// 索引只在后台队列构建/加载；检索是纯内存扫描（约数百条），可在搜索线程直接调用。
final class SystemSettingsSearchService {
    static let shared = SystemSettingsSearchService()

    static let enabledDefaultsKey = "systemSettingsSearchEnabled"

    /// 默认开启：与 Raycast / Alfred 一致，可在「设置 › 搜索 › 系统设置搜索」关闭
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledDefaultsKey) as? Bool ?? true
    }

    /// 预计算好的匹配输入：小写标题 / 别名、去标点形式与拼音，避免每次按键重复转换
    struct MatchInput {
        let title: String
        let normalizedTitle: String
        let aliases: [String]
        let normalizedAliases: [String]
        let keywords: [String]
        let pinyinFull: String
        let pinyinAcronym: String
        let isPane: Bool

        init(title: String, aliases: [String] = [], keywords: [String] = [], isPane: Bool) {
            self.title = title.lowercased()
            self.normalizedTitle = SystemSettingsSearchService.normalizedForMatching(title)
            let lowercasedAliases = aliases.map { $0.lowercased() }
            self.aliases = lowercasedAliases
            self.normalizedAliases = lowercasedAliases.map {
                SystemSettingsSearchService.normalizedForMatching($0)
            }
            self.keywords = keywords.map { $0.lowercased() }
            // 只做一次拼音转换：pinyinAcronym 内部会再算一遍全拼，这里复用结果
            let pinyin = title.pinyin
            self.pinyinFull = pinyin.replacingOccurrences(of: " ", with: "").lowercased()
            self.pinyinAcronym = pinyin
                .components(separatedBy: " ")
                .compactMap { $0.first }
                .map(String.init)
                .joined()
                .lowercased()
            self.isPane = isPane
        }
    }

    private struct IndexedEntry {
        let entry: SystemSettingsEntry
        let input: MatchInput
    }

    /// 仅关键词包含命中的弱匹配上限：最多保留 2 条，避免无关面板挤占结果
    private static let weakMatchCeiling = 36
    private static let maxWeakResults = 2

    private let queue = DispatchQueue(label: "com.launchx.systemsettings", qos: .utility)
    private let lock = NSLock()
    private var indexedEntries: [IndexedEntry] = []
    private var panesByID: [String: SystemSettingsPane] = [:]
    private var iconCache: [String: NSImage] = [:]

    /// 索引就绪/重建后的回调（主线程），由 SearchEngine 注入以清空查询缓存
    var onIndexUpdated: (() -> Void)?

    private init() {}

    // MARK: - 生命周期

    /// 启动时调用：异步加载缓存索引，缺失或失效则重建
    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let alreadyLoaded = !self.indexedEntries.isEmpty
            self.lock.unlock()
            guard !alreadyLoaded else { return }

            if let payload = self.readCachedPayload(), self.isValid(payload) {
                self.apply(payload)
            } else {
                let payload = SystemSettingsIndexer.buildIndex()
                self.apply(payload)
                self.write(payload)
            }
            self.notifyIndexUpdated()
        }
    }

    /// 重新扫描系统设置（设置页「重建索引」）
    func rebuild(completion: ((Int, Int) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self else { return }
            let payload = SystemSettingsIndexer.buildIndex()
            self.apply(payload)
            self.write(payload)
            self.notifyIndexUpdated()
            let statistics = self.statistics
            DispatchQueue.main.async {
                completion?(statistics.panes, statistics.entries)
            }
        }
    }

    /// 索引就绪/重建后通知外部：此前缓存的查询结果里没有系统设置项
    private func notifyIndexUpdated() {
        DispatchQueue.main.async { [weak self] in
            self?.onIndexUpdated?()
        }
    }

    var statistics: (panes: Int, entries: Int) {
        lock.lock()
        defer { lock.unlock() }
        return (panesByID.count, indexedEntries.count)
    }

    // MARK: - 检索

    func search(query: String, limit: Int = 5) -> [SearchResult] {
        guard Self.isEnabled else { return [] }

        let query = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return [] }

        lock.lock()
        let snapshot = indexedEntries
        lock.unlock()
        guard !snapshot.isEmpty else { return [] }

        var scored: [(item: IndexedEntry, score: Int)] = []
        for item in snapshot {
            if let score = Self.matchScore(item.input, query: query) {
                scored.append((item, score))
            }
        }
        guard !scored.isEmpty else { return [] }

        scored.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            // 同分时面板级优先于子项，其次标题更短（更精确）的在前
            let lhsIsPane = lhs.item.entry.anchor == nil
            let rhsIsPane = rhs.item.entry.anchor == nil
            if lhsIsPane != rhsIsPane { return lhsIsPane }
            if lhs.item.input.title.count != rhs.item.input.title.count {
                return lhs.item.input.title.count < rhs.item.input.title.count
            }
            return lhs.item.input.title < rhs.item.input.title
        }

        var results: [SearchResult] = []
        var weakCount = 0
        for candidate in scored {
            if candidate.score <= Self.weakMatchCeiling {
                guard weakCount < Self.maxWeakResults else { continue }
                weakCount += 1
            }
            results.append(makeSearchResult(for: candidate.item))
            if results.count == limit { break }
        }
        return results
    }

    /// 打分规则（纯函数，便于单测）：标题/别名精确命中优先，关键词次之，中文标题支持拼音
    static func matchScore(_ input: MatchInput, query: String) -> Int? {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return nil }
        let normalizedQuery = normalizedForMatching(query)

        if input.title == query { return 100 }
        if !normalizedQuery.isEmpty, input.normalizedTitle == normalizedQuery { return 98 }

        // 英文名等别名精确命中：搜「bluetooth」「wifi」直接落到对应面板
        if input.aliases.contains(query) { return 96 }
        if !normalizedQuery.isEmpty, input.normalizedAliases.contains(normalizedQuery) {
            return 96
        }

        if input.title.hasPrefix(query) { return 88 }
        if !normalizedQuery.isEmpty, input.normalizedTitle.hasPrefix(normalizedQuery) { return 86 }
        // 单字符不参与英文别名/拼音前缀匹配，避免输入第一个字母就刷出大量面板
        if query.count >= 2 {
            if input.aliases.contains(where: { $0.hasPrefix(query) }) { return 80 }
            if !normalizedQuery.isEmpty,
                input.normalizedAliases.contains(where: { $0.hasPrefix(normalizedQuery) })
            {
                return 80
            }
        }
        if input.title.contains(query) { return 72 }
        if !normalizedQuery.isEmpty, input.normalizedTitle.contains(normalizedQuery) { return 72 }

        // 关键词：面板级关键词由子项聚合而来，权重低于子项自身的精确匹配
        if input.keywords.contains(query) { return input.isPane ? 50 : 58 }
        if input.keywords.contains(where: { $0.hasPrefix(query) }) { return input.isPane ? 42 : 46 }
        if query.count >= 2, input.keywords.contains(where: { $0.contains(query) }) { return 34 }
        if query.count >= 2, !normalizedQuery.isEmpty,
            input.normalizedAliases.contains(where: { $0.contains(normalizedQuery) })
        {
            return 36
        }

        guard query.unicodeScalars.allSatisfy({ $0.isASCII }) else { return nil }
        if !input.pinyinAcronym.isEmpty, input.pinyinAcronym == query { return 64 }
        guard query.count >= 2 else { return nil }
        if !input.pinyinFull.isEmpty, input.pinyinFull.hasPrefix(query) { return 44 }
        if !input.pinyinAcronym.isEmpty, input.pinyinAcronym.hasPrefix(query) { return 28 }
        return nil
    }

    /// 去掉空格与标点、统一小写，使「wifi」能命中「Wi‑Fi」、「gong xiang」能命中「共享」
    static func normalizedForMatching(_ value: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in value.lowercased().unicodeScalars
        where CharacterSet.alphanumerics.contains(scalar) {
            scalars.append(scalar)
        }
        return String(scalars)
    }

    // MARK: - 结果组装

    private func makeSearchResult(for item: IndexedEntry) -> SearchResult {
        let entry = item.entry
        let subtitle = entry.anchor == nil ? "系统设置" : "系统设置 › \(entry.paneTitle)"
        return SearchResult(
            name: entry.title,
            path: entry.primaryURL,
            icon: icon(for: entry.paneID),
            isDirectory: false,
            isSystemSettings: true,
            subtitle: subtitle,
            fallbackPath: entry.fallbackURL
        )
    }

    private func icon(for paneID: String) -> NSImage {
        lock.lock()
        if let cached = iconCache[paneID] {
            lock.unlock()
            return cached
        }
        let pane = panesByID[paneID]
        lock.unlock()

        let image = Self.makeIcon(for: pane)

        lock.lock()
        iconCache[paneID] = image
        lock.unlock()
        return image
    }

    static func makeIcon(for pane: SystemSettingsPane?) -> NSImage {
        let targetSize = NSSize(width: 32, height: 32)

        if let symbolName = pane?.symbolName,
            let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        {
            symbol.size = targetSize
            return symbol
        }
        if let bundlePath = pane?.bundlePath, FileManager.default.fileExists(atPath: bundlePath) {
            let fileIcon = NSWorkspace.shared.icon(forFile: bundlePath)
            fileIcon.size = targetSize
            return fileIcon
        }
        let fallback =
            NSImage(systemSymbolName: "gearshape.fill", accessibilityDescription: "System Settings")
            ?? NSImage()
        fallback.size = targetSize
        return fallback
    }

    // MARK: - 索引装载

    private func apply(_ payload: SystemSettingsIndexPayload) {
        var indexed: [IndexedEntry] = []
        indexed.reserveCapacity(payload.entries.count)
        for entry in payload.entries {
            let input = MatchInput(
                title: entry.title,
                aliases: entry.aliases,
                keywords: entry.keywords,
                isPane: entry.anchor == nil
            )
            indexed.append(IndexedEntry(entry: entry, input: input))
        }

        var panes: [String: SystemSettingsPane] = [:]
        panes.reserveCapacity(payload.panes.count)
        for pane in payload.panes {
            panes[pane.bundleID] = pane
        }

        lock.lock()
        panesByID = panes
        indexedEntries = indexed
        iconCache.removeAll()
        lock.unlock()
    }

    private func isValid(_ payload: SystemSettingsIndexPayload) -> Bool {
        payload.schemaVersion == SystemSettingsIndexPayload.currentSchemaVersion
            && payload.osBuild == ProcessInfo.processInfo.operatingSystemVersionString
            && payload.localeKey == SystemSettingsIndexer.currentLocaleKey()
            && !payload.entries.isEmpty
    }

    private var cacheFileURL: URL? {
        guard
            let appSupport = FileManager.default.urls(
                for: .applicationSupportDirectory, in: .userDomainMask
            ).first
        else { return nil }

        let directory = appSupport.appendingPathComponent("LaunchX", isDirectory: true)
        if !FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
        }
        return directory.appendingPathComponent("system_settings_index.json")
    }

    private func readCachedPayload() -> SystemSettingsIndexPayload? {
        guard let url = cacheFileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SystemSettingsIndexPayload.self, from: data)
    }

    private func write(_ payload: SystemSettingsIndexPayload) {
        guard let url = cacheFileURL, let data = try? JSONEncoder().encode(payload) else {
            return
        }
        try? data.write(to: url, options: .atomic)
    }
}

// MARK: - 打开系统设置

/// 深链打开：首选形式失败时退到备用 bundle id，再失败则直接打开设置 App。
/// 必须走 AppOpener（AppOpenerTests 的源码守卫禁止直接调用 NSWorkspace 打开）。
enum SystemSettingsLauncher {
    static func open(primaryURL: String, fallbackURL: String?) {
        guard let url = URL(string: primaryURL) else {
            openSettingsApp()
            return
        }

        AppOpener.open(url) { error in
            guard error != nil else { return }

            if let fallbackURL, let legacyURL = URL(string: fallbackURL) {
                AppOpener.open(legacyURL) { legacyError in
                    if legacyError != nil { openSettingsApp() }
                }
            } else {
                openSettingsApp()
            }
        }
    }

    static func openSettingsApp() {
        AppOpener.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
    }
}
