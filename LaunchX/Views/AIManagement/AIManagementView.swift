import SwiftUI

/// AI 管理主面板：Claude / Codex / OpenCode / Grok / Hermes / Pi
struct AIManagementView: View {
    @State private var selectedTarget: AppTarget = .claude

    var body: some View {
        HSplitView {
            targetList
                .frame(minWidth: 180, maxWidth: 200)

            AITargetSettingsView(target: selectedTarget)
                .id(selectedTarget)
                .frame(minWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var targetList: some View {
        SettingsSidebarContainer {
            ForEach(AppTarget.allCases, id: \.self) { target in
                SettingsSidebarItem(
                    title: target.displayName,
                    subtitle: target.configFormatName,
                    isSelected: selectedTarget == target,
                    action: { selectedTarget = target },
                    leading: { AITargetIcon(target: target, size: 20) },
                    trailing: {
                        Circle()
                            .fill(
                                CLITargetPaths.isInstalled(target)
                                    ? Color.green : Color.secondary.opacity(0.25)
                            )
                            .frame(width: 5, height: 5)
                            .help(
                                CLITargetPaths.isInstalled(target)
                                    ? "已安装" : "未检测到安装")
                    }
                )
            }

            Spacer(minLength: 0)

            SettingsSidebarFooter {
                Text("Provider · MCP · Skills · 上下文")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
