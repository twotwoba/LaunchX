import SwiftUI

/// Provider 列表视图
struct ProviderListView: View {
    var target: AppTarget = .claude

    @StateObject private var service = ClaudeProviderService.shared
    @State private var showingAddSheet = false
    @State private var editingProvider: ClaudeProvider?
    @State private var showError = false
    @State private var errorMessage = ""

    private var targetProviders: [ClaudeProvider] {
        service.providers.filter { $0.apps.contains(target) }
    }

    var body: some View {
        SettingsCard(
            "Provider",
            contentPadding: .settingsCardList,
            accessory: {
                HStack(spacing: 8) {
                    if target != .claude && target != .codex {
                        Button("从配置导入") {
                            if let imported = service.importDefaultProvider(for: target) {
                                editingProvider = imported
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button("添加") {
                        showingAddSheet = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        ) {
            if targetProviders.isEmpty {
                SettingsEmptyState(
                    systemImage: "server.rack",
                    title: "暂无 Provider",
                    message: "点击「添加」为 \(target.displayName) 配置 Provider"
                )
            } else {
                ForEach(Array(targetProviders.enumerated()), id: \.element.id) {
                    index, provider in
                    if index > 0 {
                        SettingsCardDivider(leadingInset: SettingsMetrics.listRowHorizontal)
                    }

                    ProviderRowView(
                        provider: provider,
                        isCurrent: provider.currentApps.contains(target),
                        onActivate: { activateProvider(provider) },
                        onEdit: { editingProvider = provider },
                        onDelete: { deleteProvider(provider) }
                    )
                }
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            ProviderFormView(isPresented: $showingAddSheet, target: target)
        }
        .sheet(item: $editingProvider) { provider in
            ProviderFormView(
                isPresented: Binding(
                    get: { editingProvider != nil },
                    set: { if !$0 { editingProvider = nil } }
                ),
                editingProvider: provider,
                target: target
            )
        }
        .alert("错误", isPresented: $showError) {
            Button("确定", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    private func activateProvider(_ provider: ClaudeProvider) {
        do {
            try service.switchProvider(to: provider, for: target)
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    private func deleteProvider(_ provider: ClaudeProvider) {
        do {
            if try !service.deleteProvider(provider) {
                errorMessage = "无法删除当前激活的 Provider，请先切换到其他 Provider"
                showError = true
            }
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }
}

// MARK: - Provider Row

struct ProviderRowView: View {
    let provider: ClaudeProvider
    let isCurrent: Bool
    let onActivate: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var subtitle: String {
        var parts = [provider.category.displayName]
        if let baseUrl = provider.baseUrl {
            parts.append(baseUrl)
        }
        if provider.allModels.count > 1 {
            parts.append("\(provider.allModels.count) models")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        SettingsListRow(
            title: provider.name,
            subtitle: subtitle,
            isEmphasized: isCurrent,
            leading: {
                Image(systemName: provider.category.iconName)
                    .font(.system(size: 15))
                    .foregroundStyle(Color(hex: provider.iconColor ?? "#007AFF") ?? .accentColor)
                    .frame(width: 24)
            },
            trailing: { _ in
                HStack(spacing: 8) {
                    if isCurrent {
                        Text("当前")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.green)
                    } else {
                        Button("启用", action: onActivate)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.mini)
                    }

                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("编辑")

                    if !isCurrent {
                        Button(action: onDelete) {
                            Image(systemName: "trash")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.red.opacity(0.7))
                        .help("删除")
                    }
                }
            }
        )
    }
}

// MARK: - Color Extension

extension Color {
    init?(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")
        guard hexSanitized.count == 6 else { return nil }
        var rgb: UInt64 = 0
        Scanner(string: hexSanitized).scanHexInt64(&rgb)
        self.init(
            red: Double((rgb & 0xFF0000) >> 16) / 255.0,
            green: Double((rgb & 0x00FF00) >> 8) / 255.0,
            blue: Double(rgb & 0x0000FF) / 255.0
        )
    }
}
