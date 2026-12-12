import AppKit
import SwiftUI

enum AITargetTab: String, CaseIterable, Identifiable {
    case providers
    case context
    case mcp
    case skills

    var id: String { rawValue }

    var title: String {
        switch self {
        case .providers: return "Provider"
        case .context: return "上下文"
        case .mcp: return "MCP"
        case .skills: return "Skills"
        }
    }

    var iconName: String {
        switch self {
        case .providers: return "server.rack"
        case .context: return "text.bubble"
        case .mcp: return "puzzlepiece.extension"
        case .skills: return "wand.and.stars"
        }
    }
}

struct AITargetSettingsView: View {
    let target: AppTarget

    @StateObject private var providerService = ClaudeProviderService.shared
    @State private var selectedTab: AITargetTab = .providers
    @State private var settings: AITargetSwitcherSettings
    @State private var showHotKeyPopover = false

    private let labelWidth: CGFloat = 140

    init(target: AppTarget) {
        self.target = target
        _settings = State(initialValue: AITargetSwitcherSettings.load(for: target))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                Divider()
                hotKeyRow
                aliasRow
                Divider().padding(.top, 16)
                tabBar
                Divider().padding(.top, 8)
                content
            }
        }
        .onAppear(perform: handleAppear)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: SettingsHeaderStyle.iconTitleSpacing) {
            AITargetIcon(target: target, size: SettingsHeaderStyle.iconFrameSize)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(target.displayName)
                        .font(SettingsHeaderStyle.titleFont)
                        .fontWeight(SettingsHeaderStyle.titleFontWeight)
                    Text(target.configFormatName)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.1))
                        .cornerRadius(3)
                }
                if let path = CLITargetPaths.providerFile(for: target)?.path {
                    Text(path)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Button {
                AppOpener.open(CLITargetPaths.rootDirectory(for: target))
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
            .help("打开配置目录")

            Toggle("", isOn: $settings.isEnabled)
                .toggleStyle(.switch)
                .onChange(of: settings.isEnabled) { _, enabled in
                    settings.save(for: target)
                    if enabled {
                        if settings.hotKeyCode != 0 {
                            HotKeyService.shared.registerAIHotKey(
                                target,
                                keyCode: settings.hotKeyCode,
                                modifiers: settings.hotKeyModifiers
                            )
                        }
                    } else {
                        HotKeyService.shared.unregisterAIHotKey(target)
                    }
                }
        }
        .padding(.horizontal, SettingsHeaderStyle.horizontalPadding)
        .padding(.top, SettingsHeaderStyle.topPadding)
        .padding(.bottom, SettingsHeaderStyle.bottomPadding)
    }

    // MARK: - Hotkey / Alias

    private var hotKeyRow: some View {
        HStack {
            Text("直接打开扩展快捷键:")
                .frame(width: labelWidth, alignment: .trailing)
            ExtensionHotKeyButton(
                keyCode: $settings.hotKeyCode,
                modifiers: $settings.hotKeyModifiers,
                showPopover: $showHotKeyPopover
            )
            .popover(isPresented: $showHotKeyPopover) {
                ExtensionHotKeyRecorderPopover(
                    keyCode: $settings.hotKeyCode,
                    modifiers: $settings.hotKeyModifiers,
                    isPresented: $showHotKeyPopover,
                    exampleKey: String(target.defaultAlias.prefix(1)).uppercased(),
                    onSave: { settings.save(for: target) },
                    onUnregister: { HotKeyService.shared.unregisterAIHotKey(target) },
                    onRegister: { keyCode, modifiers in
                        HotKeyService.shared.registerAIHotKey(
                            target, keyCode: keyCode, modifiers: modifiers)
                    },
                    checkConflict: { keyCode, modifiers in
                        HotKeyService.shared.checkConflict(
                            keyCode: keyCode,
                            modifiers: modifiers,
                            excludingMainHotKey: false
                        )
                    }
                )
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private var aliasRow: some View {
        HStack {
            Text("别名:")
                .frame(width: labelWidth, alignment: .trailing)
            TextField(target.defaultAlias, text: $settings.alias)
                .textFieldStyle(.roundedBorder)
                .frame(width: 100)
                .onChange(of: settings.alias) { _, _ in
                    settings.save(for: target)
                }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    // MARK: - Tab

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(AITargetTab.allCases) { tab in
                Button(action: { selectedTab = tab }) {
                    HStack(spacing: 6) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 12))
                        Text(tab.title)
                            .font(.system(size: 13))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(selectedTab == tab ? Color.accentColor.opacity(0.15) : Color.clear)
                    .foregroundColor(selectedTab == tab ? .accentColor : .secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(8)
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        Group {
            switch selectedTab {
            case .providers:
                ProviderListView(target: target)
            case .context:
                if target.supportsContextPrompt {
                    ContextPromptListView(app: target)
                } else {
                    contextUnsupportedView
                }
            case .mcp:
                McpServerListView(target: target)
            case .skills:
                SkillListView(target: target)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var contextUnsupportedView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "text.bubble")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
            Text("Hermes 不支持全局上下文文件")
                .foregroundColor(.secondary)
            Text("Hermes 只读取项目级 AGENTS.md，以及全局 SOUL.md（身份文件）。\n为避免覆盖 SOUL.md，本面板不提供上下文写入。")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 首次导入

    private func handleAppear() {
        switch target {
        case .claude:
            if providerService.providers.filter({ $0.apps.contains(.claude) }).isEmpty {
                _ = providerService.importDefaultConfig()
            }
        case .codex:
            if providerService.providers.filter({ $0.apps.contains(.codex) }).isEmpty {
                _ = providerService.importDefaultCodexConfig()
            }
            if ClaudeMcpService.shared.servers.filter({ $0.apps.contains(.codex) }).isEmpty {
                _ = ClaudeMcpService.shared.importFromTarget(.codex)
            }
        default:
            break
        }
    }
}

// MARK: - Icon

struct AITargetIcon: View {
    let target: AppTarget
    var size: CGFloat = 20

    var body: some View {
        if let name = target.iconImageName, let logo = NSImage(named: name) {
            Image(nsImage: logo)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [accent.opacity(0.8), accent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: target.iconName)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundColor(.white)
            }
            .frame(width: size, height: size)
        }
    }

    private var accent: Color {
        switch target {
        case .claude: return .brown
        case .codex: return .green
        case .opencode: return .indigo
        case .grok: return .orange
        case .hermes: return .purple
        case .pi: return .teal
        }
    }
}
