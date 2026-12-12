import Foundation

/// 应用配置备份模型，覆盖通用、搜索、工具管理、高级扩展、AI 管理与性能的全部设置与数据。
/// 历史记录、索引缓存、系统权限/登录项等与本机强绑定的状态不在备份范围内。
struct BackupModel: Codable {
    /// 备份元数据
    struct Metadata: Codable {
        let version: String
        let exportDate: Date
        let appVersion: String?
        let deviceName: String?
    }

    let metadata: Metadata

    // MARK: - 通用（4.0）

    let generalSettings: GeneralSettingsBackup?

    // MARK: - 搜索（4.0）

    let searchSettings: SearchSettingsBackup?

    // MARK: - 工具管理（4.0）

    let toolsBackup: ToolsConfigBackup?

    // MARK: - 性能（4.0）

    let diskWriteSettings: DiskWriteOptimizationSettings?

    // MARK: - 高级扩展 - 剪贴板

    let clipboardSettings: ClipboardSettings

    // MARK: - 高级扩展 - Snippets

    let snippetSettings: SnippetSettings
    let snippets: [SnippetItem]

    // MARK: - 高级扩展 - AI 翻译

    let aiTranslateSettings: AITranslateSettings

    // MARK: - 高级扩展 - 书签搜索

    let bookmarkSettings: BookmarkSettings

    // MARK: - 高级扩展 - 2FA 短信

    let twoFactorAuthSettings: TwoFactorAuthSettings

    // MARK: - 高级扩展 - 终端

    let terminalSettings: TerminalSettings

    // MARK: - 高级扩展 - 提醒事项

    let remindersSettings: RemindersSettings

    // MARK: - 高级扩展 - 汇率 / 计算器（4.0）

    let currencySettings: CurrencySettings?
    let calculatorSettings: CalculatorSettings?

    // MARK: - AI 管理

    let claudeCodeSwitcherSettings: ClaudeCodeSwitcherSettings
    let claudeProviders: [ClaudeProvider]
    let mcpServers: [McpServer]?
    let aiTargetSwitcherSettings: [String: AITargetSwitcherSettings]?
    let contextPrompts: [ContextPrompt]?
    let skills: [ClaudeSkill]?
    let skillRepos: [SkillRepo]?
    let managedMcpNames: [String: [String]]?

    /// 备份文件版本校验错误
    struct UnsupportedVersionError: Error, LocalizedError {
        let version: String
        var errorDescription: String? {
            "不支持的备份版本（\(version)），请使用 v2.0 / v3.0 / v4.0 格式导出的文件"
        }
    }

    /// 自定义解码器，校验版本号
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let metadata = try container.decode(Metadata.self, forKey: .metadata)

        guard metadata.version == "2.0" || metadata.version == "3.0" || metadata.version == "4.0"
        else {
            throw UnsupportedVersionError(version: metadata.version)
        }

        self.metadata = metadata

        // 4.0 新增，缺失时保持 nil（导入时对应模块保持原样）
        generalSettings = try container.decodeIfPresent(
            GeneralSettingsBackup.self, forKey: .generalSettings)
        searchSettings = try container.decodeIfPresent(
            SearchSettingsBackup.self, forKey: .searchSettings)
        toolsBackup = try container.decodeIfPresent(ToolsConfigBackup.self, forKey: .toolsBackup)
        diskWriteSettings = try container.decodeIfPresent(
            DiskWriteOptimizationSettings.self, forKey: .diskWriteSettings)
        currencySettings = try container.decodeIfPresent(
            CurrencySettings.self, forKey: .currencySettings)
        calculatorSettings = try container.decodeIfPresent(
            CalculatorSettings.self, forKey: .calculatorSettings)
        managedMcpNames = try container.decodeIfPresent(
            [String: [String]].self, forKey: .managedMcpNames)

        // 高级扩展（2.0 起）
        clipboardSettings = try container.decode(ClipboardSettings.self, forKey: .clipboardSettings)
        snippetSettings = try container.decode(SnippetSettings.self, forKey: .snippetSettings)
        snippets = try container.decode([SnippetItem].self, forKey: .snippets)
        aiTranslateSettings = try container.decode(
            AITranslateSettings.self, forKey: .aiTranslateSettings)
        bookmarkSettings = try container.decode(BookmarkSettings.self, forKey: .bookmarkSettings)
        twoFactorAuthSettings = try container.decode(
            TwoFactorAuthSettings.self, forKey: .twoFactorAuthSettings)
        terminalSettings = try container.decode(TerminalSettings.self, forKey: .terminalSettings)
        remindersSettings = try container.decode(
            RemindersSettings.self, forKey: .remindersSettings)

        // AI 管理（3.0 起）
        claudeCodeSwitcherSettings = try container.decode(
            ClaudeCodeSwitcherSettings.self, forKey: .claudeCodeSwitcherSettings)
        claudeProviders = try container.decode([ClaudeProvider].self, forKey: .claudeProviders)
        mcpServers = try container.decodeIfPresent([McpServer].self, forKey: .mcpServers)
        aiTargetSwitcherSettings = try container.decodeIfPresent(
            [String: AITargetSwitcherSettings].self, forKey: .aiTargetSwitcherSettings)
        contextPrompts = try container.decodeIfPresent([ContextPrompt].self, forKey: .contextPrompts)
        skills = try container.decodeIfPresent([ClaudeSkill].self, forKey: .skills)
        skillRepos = try container.decodeIfPresent([SkillRepo].self, forKey: .skillRepos)
    }

    // 用于 createCurrent() 的直接初始化
    init(
        metadata: Metadata,
        generalSettings: GeneralSettingsBackup? = nil,
        searchSettings: SearchSettingsBackup? = nil,
        toolsBackup: ToolsConfigBackup? = nil,
        diskWriteSettings: DiskWriteOptimizationSettings? = nil,
        clipboardSettings: ClipboardSettings,
        snippetSettings: SnippetSettings,
        snippets: [SnippetItem],
        aiTranslateSettings: AITranslateSettings,
        bookmarkSettings: BookmarkSettings,
        twoFactorAuthSettings: TwoFactorAuthSettings,
        terminalSettings: TerminalSettings,
        remindersSettings: RemindersSettings,
        currencySettings: CurrencySettings? = nil,
        calculatorSettings: CalculatorSettings? = nil,
        claudeCodeSwitcherSettings: ClaudeCodeSwitcherSettings,
        claudeProviders: [ClaudeProvider],
        mcpServers: [McpServer]? = nil,
        aiTargetSwitcherSettings: [String: AITargetSwitcherSettings]? = nil,
        contextPrompts: [ContextPrompt]? = nil,
        skills: [ClaudeSkill]? = nil,
        skillRepos: [SkillRepo]? = nil,
        managedMcpNames: [String: [String]]? = nil
    ) {
        self.metadata = metadata
        self.generalSettings = generalSettings
        self.searchSettings = searchSettings
        self.toolsBackup = toolsBackup
        self.diskWriteSettings = diskWriteSettings
        self.clipboardSettings = clipboardSettings
        self.snippetSettings = snippetSettings
        self.snippets = snippets
        self.aiTranslateSettings = aiTranslateSettings
        self.bookmarkSettings = bookmarkSettings
        self.twoFactorAuthSettings = twoFactorAuthSettings
        self.terminalSettings = terminalSettings
        self.remindersSettings = remindersSettings
        self.currencySettings = currencySettings
        self.calculatorSettings = calculatorSettings
        self.claudeCodeSwitcherSettings = claudeCodeSwitcherSettings
        self.claudeProviders = claudeProviders
        self.mcpServers = mcpServers
        self.aiTargetSwitcherSettings = aiTargetSwitcherSettings
        self.contextPrompts = contextPrompts
        self.skills = skills
        self.skillRepos = skillRepos
        self.managedMcpNames = managedMcpNames
    }
}

// MARK: - 编解码

extension BackupModel {
    /// 导出编码器：键排序 + ISO8601 日期，便于人工查看与比对
    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    /// 导入解码器：日期同时兼容 4.0 的 ISO8601 字符串与 v2/v3 的参考时间秒数
    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()

            if let seconds = try? container.decode(Double.self) {
                return Date(timeIntervalSinceReferenceDate: seconds)
            }

            let raw = try container.decode(String.self)
            if let date = ISO8601DateFormatter().date(from: raw) {
                return date
            }

            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZ"
            if let date = formatter.date(from: raw) {
                return date
            }

            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "无法解析日期：\(raw)")
        }
        return decoder
    }
}

extension BackupModel {
    /// 创建当前应用配置的备份
    static func createCurrent() -> BackupModel {
        BackupModel(
            metadata: Metadata(
                version: "4.0",
                exportDate: Date(),
                appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
                deviceName: Host.current().localizedName
            ),
            generalSettings: GeneralSettingsBackup.read(),
            searchSettings: SearchSettingsBackup.read(),
            toolsBackup: ToolsConfigBackup.read(),
            diskWriteSettings: DiskWriteOptimizationSettings.load(),
            clipboardSettings: ClipboardSettings.load(),
            snippetSettings: SnippetSettings.load(),
            snippets: SnippetService.shared.snippets,
            aiTranslateSettings: AITranslateSettings.load(),
            bookmarkSettings: BookmarkSettings.load(),
            twoFactorAuthSettings: TwoFactorAuthSettings.load(),
            terminalSettings: TerminalSettings.load(),
            remindersSettings: RemindersSettings.load(),
            currencySettings: CurrencySettings.load(),
            calculatorSettings: CalculatorSettings.load(),
            claudeCodeSwitcherSettings: ClaudeCodeSwitcherSettings.load(),
            claudeProviders: ClaudeDataStore.shared.loadProviders(),
            mcpServers: ClaudeDataStore.shared.loadMcpServers(),
            aiTargetSwitcherSettings: Dictionary(
                uniqueKeysWithValues: AppTarget.allCases.map {
                    ($0.rawValue, AITargetSwitcherSettings.load(for: $0))
                }),
            contextPrompts: ClaudeDataStore.shared.loadContextPrompts(),
            skills: ClaudeDataStore.shared.loadSkills(),
            skillRepos: ClaudeDataStore.shared.loadSkillRepos(),
            managedMcpNames: Dictionary(
                uniqueKeysWithValues: ClaudeDataStore.shared.loadManagedMCPNames().map {
                    ($0.key.rawValue, $0.value.sorted())
                })
        )
    }

    /// 将备份应用到当前系统
    func apply() throws {
        // 通用 / 搜索 / 工具管理 / 性能（4.0 新增，旧备份不含这些字段时保持原样）
        if let generalSettings {
            generalSettings.write()
            generalSettings.applyRuntimeChanges()
        }
        if let searchSettings {
            searchSettings.write()
            searchSettings.applyRuntimeChanges()
        }
        if let toolsBackup {
            toolsBackup.write()
            toolsBackup.applyRuntimeChanges()
        }
        diskWriteSettings?.save()

        // 逐一还原各高级扩展模块配置
        clipboardSettings.save()
        snippetSettings.save()
        aiTranslateSettings.save()
        bookmarkSettings.save()
        twoFactorAuthSettings.save()
        terminalSettings.save()
        remindersSettings.save()
        currencySettings?.save()
        calculatorSettings?.save()
        claudeCodeSwitcherSettings.save()

        // 还原 Claude Providers
        try? ClaudeDataStore.shared.saveProviders(claudeProviders)

        // 还原 MCP 服务器配置（仅当备份中包含时）
        if let mcpServers {
            try? ClaudeDataStore.shared.saveMcpServers(mcpServers)
            try? ClaudeMcpService.shared.syncAll()
        }

        if let managedMcpNames {
            var names: [AppTarget: Set<String>] = [:]
            for (raw, values) in managedMcpNames {
                if let target = AppTarget(rawValue: raw) {
                    names[target] = Set(values)
                }
            }
            try? ClaudeDataStore.shared.saveManagedMCPNames(names)
        }

        if let contextPrompts {
            try? ClaudeDataStore.shared.saveContextPrompts(contextPrompts)
            for prompt in contextPrompts {
                for app in prompt.currentApps {
                    try? ContextPromptService.shared.writeContextFile(
                        content: prompt.content, promptId: prompt.id, for: app)
                }
            }
        }
        if let skills {
            try? ClaudeDataStore.shared.saveSkills(skills)
            ClaudeSkillService.shared.syncAllEnabled()
        }
        if let skillRepos {
            try? ClaudeDataStore.shared.saveSkillRepos(skillRepos)
        }
        if let aiTargetSwitcherSettings {
            for (raw, settings) in aiTargetSwitcherSettings {
                if let target = AppTarget(rawValue: raw) {
                    settings.save(for: target)
                }
            }
        }

        // Snippets 走服务层整体替换，保证内存、磁盘与监听状态一致
        SnippetService.shared.replaceAll(snippets)

        // 触发全局刷新通知
        NotificationCenter.default.post(
            name: NSNotification.Name("AppConfigDidImport"), object: nil)
    }
}
