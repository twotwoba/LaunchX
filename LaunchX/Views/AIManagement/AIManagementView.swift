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
        VStack(alignment: .leading, spacing: 0) {
            ForEach(AppTarget.allCases, id: \.self) { target in
                AITargetSidebarItem(
                    target: target,
                    isSelected: selectedTarget == target
                ) {
                    selectedTarget = target
                }
            }
            Spacer()
            Divider()
                .padding(.horizontal, 8)
            Text("Provider · MCP · Skills · 上下文")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
        }
        .padding(.top, 12)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

private struct AITargetSidebarItem: View {
    let target: AppTarget
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                AITargetIcon(target: target, size: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(target.displayName)
                        .foregroundColor(.primary)
                        .font(.system(size: 12))
                    Text(target.configFormatName)
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Circle()
                    .fill(CLITargetPaths.isInstalled(target) ? Color.green : Color.secondary.opacity(0.25))
                    .frame(width: 5, height: 5)
                    .help(CLITargetPaths.isInstalled(target) ? "已安装" : "未检测到安装")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .background(isSelected ? Color.accentColor.opacity(0.2) : Color.clear)
            .cornerRadius(6)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .padding(.horizontal, 8)
    }
}
