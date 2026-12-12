import AppKit
import SwiftUI

enum AdvancedExtensionType: String, CaseIterable, Identifiable {
    case clipboard = "剪贴板"
    case snippet = "Snippet"
    case aiTranslate = "AI 翻译"
    case bookmarkSearch = "搜索书签"
    case twoFactorAuth = "2FA 短信"
    case reminders = "提醒事项"
    case terminal = "终端"
    case currency = "汇率换算"

    var id: String { rawValue }

    private static var isMacOS26OrLater: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26
    }

    static var availableCases: [AdvancedExtensionType] {
        if isMacOS26OrLater {
            return allCases.filter { $0 != .twoFactorAuth }
        }
        return allCases
    }

    /// 官方品牌 logo 的 asset 名（若有），优先于 SF Symbol 显示
    var iconImageName: String? {
        nil
    }

    /// macOS 自带应用的 bundle id（若用其 App 图标作为侧边栏图标）。优先级高于 SF Symbol，
    /// 解析失败（如应用未安装）时自动回退到 SF Symbol 渐变方块。
    var systemAppBundleId: String? {
        switch self {
        case .reminders: return "com.apple.reminders"
        case .terminal: return "com.apple.Terminal"
        default: return nil
        }
    }

    /// 系统应用图标缓存，避免侧边栏每次渲染都查 LaunchServices
    private static let appIconCache = NSCache<NSString, NSImage>()

    /// 按 bundle id 解析系统应用图标（带缓存）
    static func systemAppIcon(forBundleId bundleId: String) -> NSImage? {
        if let cached = appIconCache.object(forKey: bundleId as NSString) {
            return cached
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId)
        else {
            return nil
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 32, height: 32)
        appIconCache.setObject(icon, forKey: bundleId as NSString)
        return icon
    }

    var sfSymbolName: String {
        switch self {
        case .clipboard: return "doc.on.clipboard.fill"
        case .snippet: return "chevron.left.forwardslash.chevron.right"
        case .aiTranslate: return "character.bubble.fill"
        case .bookmarkSearch: return "bookmark.fill"
        case .twoFactorAuth: return "lock.shield.fill"
        case .terminal: return "terminal.fill"
        case .reminders: return "checklist"
        case .currency: return "dollarsign.arrow.circlepath"
        }
    }

    var iconColor: Color {
        switch self {
        case .clipboard: return Color(red: 230/255, green: 194/255, blue: 124/255)  // #E6C27C
        case .snippet: return .orange
        case .aiTranslate: return .indigo
        case .bookmarkSearch: return .pink
        case .twoFactorAuth: return .green
        case .terminal: return Color(red: 0.22, green: 0.22, blue: 0.24)
        case .reminders: return .purple
        case .currency: return .teal
        }
    }
}

struct AdvancedExtensionsView: View {
    @State private var selectedExtension: AdvancedExtensionType = .clipboard

    var body: some View {
        HSplitView {
            extensionList
                .frame(minWidth: 180, maxWidth: 200)

            extensionSettings
                .frame(minWidth: 400)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var extensionList: some View {
        SettingsSidebarContainer {
            ForEach(AdvancedExtensionType.availableCases) { type in
                SettingsSidebarItem(
                    title: type.rawValue,
                    isSelected: selectedExtension == type,
                    action: { selectedExtension = type },
                    leading: { ExtensionHeaderIcon(type: type, size: 20) }
                )
            }

            Spacer(minLength: 0)

            SettingsSidebarFooter {
                HStack(spacing: 8) {
                    Button {
                        BackupService.shared.exportConfiguration()
                    } label: {
                        Label("导出", systemImage: "square.and.arrow.up")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .focusable(false)

                    Button {
                        BackupService.shared.importConfiguration()
                    } label: {
                        Label("导入", systemImage: "square.and.arrow.down")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .focusable(false)
                }
            }
        }
    }

    @ViewBuilder
    private var extensionSettings: some View {
        switch selectedExtension {
        case .bookmarkSearch:
            BookmarkSearchSettingsView()
        case .clipboard:
            ClipboardSettingsView()
        case .snippet:
            SnippetSettingsView()
        case .twoFactorAuth:
            TwoFactorAuthSettingsView()
        case .aiTranslate:
            AITranslateSettingsView()
        case .terminal:
            TerminalSettingsView()
        case .reminders:
            RemindersSettingsView()
        case .currency:
            CurrencySettingsView()
        }
    }
}

#Preview {
    AdvancedExtensionsView()
        .frame(width: 700, height: 500)
}
