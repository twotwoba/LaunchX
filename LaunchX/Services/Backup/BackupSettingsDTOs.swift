import Foundation

// MARK: - 通用设置备份
//
// 通用设置散落在独立的 UserDefaults key（@AppStorage 与直接读写并存），
// 这里只做备份所需的最小读写封装，不改变应用既有的存储方式。
struct GeneralSettingsBackup: Codable {
    var windowMode: String
    var liquidGlassEnabled: Bool
    var hideStatusBarIcon: Bool
    var hyperKeyEnabled: Bool
    var quoteSwapEnabled: Bool
    var panelOpacity: Double
    var mainHotKey: MainHotKeyBackup

    private enum Keys {
        static let windowMode = "defaultWindowMode"
        static let liquidGlass = "enableLiquidGlass"
        static let hideStatusBarIcon = "hideStatusBarIcon"
        static let hyperKey = "keyRemapHyperKey"
        static let quoteSwap = "keyRemapQuoteSwap"
        static let panelOpacity = "panelGlassOpacity"
    }

    static func read(from defaults: UserDefaults = .standard) -> GeneralSettingsBackup {
        GeneralSettingsBackup(
            windowMode: defaults.string(forKey: Keys.windowMode) ?? "full",
            liquidGlassEnabled: defaults.object(forKey: Keys.liquidGlass) as? Bool ?? true,
            hideStatusBarIcon: defaults.bool(forKey: Keys.hideStatusBarIcon),
            hyperKeyEnabled: defaults.bool(forKey: Keys.hyperKey),
            quoteSwapEnabled: defaults.bool(forKey: Keys.quoteSwap),
            panelOpacity: PanelGlassStyle.opacity(from: defaults),
            mainHotKey: MainHotKeyBackup.read(from: defaults)
        )
    }

    func write(to defaults: UserDefaults = .standard) {
        defaults.set(windowMode, forKey: Keys.windowMode)
        defaults.set(liquidGlassEnabled, forKey: Keys.liquidGlass)
        defaults.set(hideStatusBarIcon, forKey: Keys.hideStatusBarIcon)
        defaults.set(hyperKeyEnabled, forKey: Keys.hyperKey)
        defaults.set(quoteSwapEnabled, forKey: Keys.quoteSwap)
        defaults.set(panelOpacity, forKey: Keys.panelOpacity)
        mainHotKey.write(to: defaults)
    }

    /// 写入后让改动立即生效：键映射、菜单栏图标、液态玻璃、面板透明度
    func applyRuntimeChanges() {
        KeyRemapService.shared.applySettings(hyper: hyperKeyEnabled, quote: quoteSwapEnabled)
        NotificationCenter.default.post(
            name: NSNotification.Name("hideStatusBarIconDidChange"), object: nil)
        NotificationCenter.default.post(
            name: NSNotification.Name("enableLiquidGlassDidChange"), object: nil)
        NotificationCenter.default.post(
            name: PanelGlassStyle.didChangeNotification, object: nil)
    }
}

// JSON 解码容错：v0.6.15 之前的备份没有 panelOpacity 字段，缺省回落默认值，
// 其余字段在旧备份中必定存在，保持必解码以便暴露真正的数据损坏。
extension GeneralSettingsBackup {
    private enum CodingKeys: String, CodingKey {
        case windowMode, liquidGlassEnabled, hideStatusBarIcon
        case hyperKeyEnabled, quoteSwapEnabled, panelOpacity, mainHotKey
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        windowMode = try container.decode(String.self, forKey: .windowMode)
        liquidGlassEnabled = try container.decode(Bool.self, forKey: .liquidGlassEnabled)
        hideStatusBarIcon = try container.decode(Bool.self, forKey: .hideStatusBarIcon)
        hyperKeyEnabled = try container.decode(Bool.self, forKey: .hyperKeyEnabled)
        quoteSwapEnabled = try container.decode(Bool.self, forKey: .quoteSwapEnabled)
        panelOpacity = try container.decodeIfPresent(Double.self, forKey: .panelOpacity)
            ?? PanelGlassStyle.defaultOpacity
        mainHotKey = try container.decode(MainHotKeyBackup.self, forKey: .mainHotKey)
    }
}

// MARK: - 主快捷键备份
//
// 主快捷键的实际注册由 HotKeyService 完成，这里只负责持久化字段往返。
// `keyCode == 0 && !useDoubleTap` 表示「未设置主快捷键」，写回时显式写 0 以与「从未配置」区分。
struct MainHotKeyBackup: Codable {
    var useDoubleTap: Bool
    var doubleTapModifier: String?
    var keyCode: UInt32
    var modifiers: UInt32

    private enum Keys {
        static let useDoubleTap = "hotKeyUseDoubleTap"
        static let doubleTapModifier = "hotKeyDoubleTapModifier"
        static let keyCode = "hotKeyKeyCode"
        static let modifiers = "hotKeyModifiers"
    }

    static func read(from defaults: UserDefaults = .standard) -> MainHotKeyBackup {
        MainHotKeyBackup(
            useDoubleTap: defaults.bool(forKey: Keys.useDoubleTap),
            doubleTapModifier: defaults.string(forKey: Keys.doubleTapModifier),
            keyCode: UInt32((defaults.object(forKey: Keys.keyCode) as? Int) ?? 0),
            modifiers: UInt32((defaults.object(forKey: Keys.modifiers) as? Int) ?? 0)
        )
    }

    func write(to defaults: UserDefaults = .standard) {
        defaults.set(useDoubleTap, forKey: Keys.useDoubleTap)
        if useDoubleTap {
            defaults.set(
                doubleTapModifier ?? DoubleTapModifier.command.rawValue,
                forKey: Keys.doubleTapModifier)
        } else {
            defaults.removeObject(forKey: Keys.doubleTapModifier)
        }
        defaults.set(Int(keyCode), forKey: Keys.keyCode)
        defaults.set(Int(modifiers), forKey: Keys.modifiers)
    }
}

// MARK: - 搜索设置备份
struct SearchSettingsBackup: Codable {
    var config: SearchConfig?
    var systemSettingsSearchEnabled: Bool?

    static func read(from defaults: UserDefaults = .standard) -> SearchSettingsBackup {
        SearchSettingsBackup(
            config: defaults.data(forKey: SearchConfig.configKey).flatMap {
                try? JSONDecoder().decode(SearchConfig.self, from: $0)
            },
            systemSettingsSearchEnabled: defaults.object(
                forKey: SystemSettingsSearchService.enabledDefaultsKey) as? Bool
        )
    }

    func write(to defaults: UserDefaults = .standard) {
        if let config, let data = try? JSONEncoder().encode(config) {
            defaults.set(data, forKey: SearchConfig.configKey)
        }
        if let systemSettingsSearchEnabled {
            defaults.set(
                systemSettingsSearchEnabled,
                forKey: SystemSettingsSearchService.enabledDefaultsKey)
        }
    }

    /// 通知搜索引擎按新范围重载索引
    func applyRuntimeChanges() {
        if let config {
            NotificationCenter.default.post(name: .searchConfigDidChange, object: config)
        }
    }
}

// MARK: - 工具管理备份
struct ToolsConfigBackup: Codable {
    var config: ToolsConfig
    var flags: Flags

    /// ToolsConfig.load() 依赖这些标记位决定是否注入默认内容，必须与配置一起备份
    struct Flags: Codable {
        var migrated: Bool
        var defaultWebLinksAdded: Bool
        var defaultUtilitiesAdded: Bool
        var defaultSystemCommandsAdded: Bool
        var coreAppsAdded: Bool
    }

    static func read(from defaults: UserDefaults = .standard) -> ToolsConfigBackup? {
        guard
            let data = defaults.data(forKey: ToolsConfig.configKey),
            let config = try? JSONDecoder().decode(ToolsConfig.self, from: data)
        else { return nil }

        return ToolsConfigBackup(
            config: config,
            flags: Flags(
                migrated: defaults.bool(forKey: ToolsConfig.migrationKey),
                defaultWebLinksAdded: defaults.bool(forKey: ToolsConfig.defaultWebLinksAddedKey),
                defaultUtilitiesAdded: defaults.bool(forKey: ToolsConfig.defaultUtilitiesAddedKey),
                defaultSystemCommandsAdded: defaults.bool(
                    forKey: ToolsConfig.defaultSystemCommandsAddedKey),
                coreAppsAdded: defaults.bool(forKey: ToolsConfig.coreAppsAddedKey)
            )
        )
    }

    /// 先写标记位再写配置，否则后续 ToolsConfig.load() 会重新追加默认网页直达/实用工具/系统命令
    func write(to defaults: UserDefaults = .standard) {
        defaults.set(flags.migrated, forKey: ToolsConfig.migrationKey)
        defaults.set(flags.defaultWebLinksAdded, forKey: ToolsConfig.defaultWebLinksAddedKey)
        defaults.set(flags.defaultUtilitiesAdded, forKey: ToolsConfig.defaultUtilitiesAddedKey)
        defaults.set(
            flags.defaultSystemCommandsAdded, forKey: ToolsConfig.defaultSystemCommandsAddedKey)
        defaults.set(flags.coreAppsAdded, forKey: ToolsConfig.coreAppsAddedKey)

        if let data = try? JSONEncoder().encode(config) {
            defaults.set(data, forKey: ToolsConfig.configKey)
        }
    }

    /// 与 ToolsConfig.save() 保持一致的两条通知
    func applyRuntimeChanges() {
        NotificationCenter.default.post(name: .toolsConfigDidChange, object: nil)
        NotificationCenter.default.post(name: .customItemsConfigDidChange, object: nil)
    }
}
