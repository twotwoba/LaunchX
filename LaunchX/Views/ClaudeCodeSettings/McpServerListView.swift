import SwiftUI

/// MCP 服务器列表视图
struct McpServerListView: View {
    var target: AppTarget = .claude

    @StateObject private var service = ClaudeMcpService.shared
    @State private var showingAddSheet = false
    @State private var editingServer: McpServer?
    @State private var showError = false
    @State private var errorMessage = ""

    private var targetServers: [McpServer] {
        service.servers.filter { $0.apps.contains(target) }
    }

    var body: some View {
        SettingsCard(
            "MCP",
            contentPadding: .settingsCardList,
            accessory: {
                HStack(spacing: 8) {
                    Button("从 \(target.displayName) 导入") {
                        _ = service.importFromTarget(target)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("添加") {
                        showingAddSheet = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        ) {
            if targetServers.isEmpty {
                SettingsEmptyState(
                    systemImage: "puzzlepiece.extension",
                    title: "暂无 MCP",
                    message: "点击「添加」创建新的 MCP，或从 \(target.displayName) 导入已有配置"
                )
            } else {
                ForEach(Array(targetServers.enumerated()), id: \.element.id) { index, server in
                    if index > 0 {
                        SettingsCardDivider(leadingInset: SettingsMetrics.listRowHorizontal)
                    }

                    McpServerRowView(
                        server: server,
                        onToggle: {
                            do {
                                try service.toggleEnabled(server)
                            } catch {
                                errorMessage = error.localizedDescription
                                showError = true
                            }
                        },
                        onEdit: { editingServer = server },
                        onDelete: {
                            do {
                                try service.deleteServer(server)
                            } catch {
                                errorMessage = error.localizedDescription
                                showError = true
                            }
                        }
                    )
                }
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            McpServerFormView(isPresented: $showingAddSheet, target: target)
        }
        .sheet(item: $editingServer) { server in
            McpServerFormView(
                isPresented: Binding(
                    get: { editingServer != nil },
                    set: { if !$0 { editingServer = nil } }
                ),
                editingServer: server,
                target: target
            )
        }
        .alert("错误", isPresented: $showError) {
            Button("确定", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }
}

// MARK: - MCP Server Row

struct McpServerRowView: View {
    let server: McpServer
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        SettingsListRow(
            title: server.name,
            subtitle: "\(server.serverType.displayName) · \(server.configSummary)",
            isDimmed: !server.isEnabled,
            leading: {
                Image(systemName: server.serverType == .stdio ? "terminal" : "globe")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            },
            trailing: { _ in
                HStack(spacing: 8) {
                    Button(action: onToggle) {
                        Image(systemName: server.isEnabled ? "pause.circle" : "play.circle")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(server.isEnabled ? Color.orange : Color.green)
                    .help(server.isEnabled ? "禁用" : "启用")

                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("编辑")

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.red.opacity(0.7))
                    .help("删除")
                }
            }
        )
    }
}
