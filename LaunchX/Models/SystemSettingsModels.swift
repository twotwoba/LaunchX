import Foundation

// MARK: - 系统设置索引模型
//
// 数据来源：/System/Library/ExtensionKit/Extensions/*.appex
// 每个设置面板是一个 ExtensionKit 扩展：
// - Info.plist 的 EXAppExtensionAttributes.SettingsExtensionAttributes 声明
//   legacyBundleIdentifier（旧版偏好面板 id，深链锚点沿用）与 searchTermsFileName
// - <locale>.lproj/<searchTermsFileName>.searchTerms 是系统设置自带的搜索词库，
//   { anchor: { localizableStrings: [{ title, index }] } }，
//   anchor 即深链锚点，index 为逗号分隔的中英文关键词

/// 一个系统设置面板（一级入口）
struct SystemSettingsPane: Codable, Hashable {
    let bundleID: String  // com.apple.Sharing-Settings.extension
    let legacyBundleID: String?  // com.apple.preferences.sharing
    let bundlePath: String
    let title: String  // 本地化面板名，如「共享」
    let symbolName: String?  // CFBundleIcons 声明的 SF Symbol
}

/// 一条可搜索的设置项：anchor == nil 为面板级，否则为面板内的子项
struct SystemSettingsEntry: Codable, Hashable {
    let paneID: String
    let paneTitle: String
    let anchor: String?
    let title: String
    let keywords: [String]  // 小写、去重、中英文合并
    let aliases: [String]  // 其他语言的标题（如英文面板名 / 子项名），用于精确匹配
    let primaryURL: String  // x-apple.systempreferences:...
    let fallbackURL: String?  // 首选形式打不开时的兜底形式
}

/// 落盘格式：带 schema / 系统版本 / 语言校验，任一不匹配即重建
struct SystemSettingsIndexPayload: Codable {
    static let currentSchemaVersion = 2

    let schemaVersion: Int
    let osBuild: String
    let localeKey: String
    let panes: [SystemSettingsPane]
    let entries: [SystemSettingsEntry]
}
