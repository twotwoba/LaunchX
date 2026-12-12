import SwiftUI

/// 上下文预设列表视图（按应用过滤；Claude / Codex 面板共用）
struct ContextPromptListView: View {
    let app: AppTarget

    @StateObject private var service = ContextPromptService.shared
    @State private var showingForm = false
    @State private var editingPrompt: ContextPrompt?
    @State private var showingPresets = false
    @State private var showError = false
    @State private var errorMessage = ""

    private var filteredPrompts: [ContextPrompt] {
        service.prompts
            .filter { $0.apps.contains(app) }
            .sorted { $0.sortIndex < $1.sortIndex }
    }

    private func isActive(_ prompt: ContextPrompt) -> Bool {
        prompt.currentApps.contains(app)
    }

    var body: some View {
        SettingsCard(
            "上下文",
            contentPadding: .settingsCardList,
            accessory: {
                HStack(spacing: 8) {
                    Button("从预设") {
                        showingPresets = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("添加") {
                        showingForm = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        ) {
            if filteredPrompts.isEmpty {
                SettingsEmptyState(
                    systemImage: "text.bubble",
                    title: "暂无上下文预设",
                    message: "点击「从预设」快速添加，或「添加」手动创建"
                )
            } else {
                ForEach(Array(filteredPrompts.enumerated()), id: \.element.id) {
                    index, prompt in
                    if index > 0 {
                        SettingsCardDivider(leadingInset: SettingsMetrics.listRowHorizontal)
                    }

                    ContextPromptRowView(
                        prompt: prompt,
                        isActive: isActive(prompt),
                        canDelete: prompt.currentApps.isEmpty,
                        onActivate: { activate(prompt) },
                        onEdit: { editingPrompt = prompt },
                        onDuplicate: { duplicate(prompt) },
                        onDelete: { delete(prompt) }
                    )
                }
            }
        }
        .sheet(isPresented: $showingForm) {
            ContextPromptFormView(isPresented: $showingForm, defaultApp: app)
        }
        .sheet(item: $editingPrompt) { prompt in
            ContextPromptFormView(
                isPresented: Binding(
                    get: { editingPrompt != nil },
                    set: { if !$0 { editingPrompt = nil } }
                ),
                editingPrompt: prompt
            )
        }
        .sheet(isPresented: $showingPresets) {
            ContextPromptPresetView(isPresented: $showingPresets, defaultApp: app)
        }
        .alert("错误", isPresented: $showError) {
            Button("确定", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    // MARK: - 操作

    private func activate(_ prompt: ContextPrompt) {
        do {
            try service.switchPrompt(to: prompt, for: app)
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    private func duplicate(_ prompt: ContextPrompt) {
        do {
            try service.duplicatePrompt(prompt)
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    private func delete(_ prompt: ContextPrompt) {
        do {
            if try !service.deletePrompt(prompt) {
                errorMessage = "无法删除当前激活的上下文预设，请先切换到其他预设"
                showError = true
            }
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }
}

// MARK: - 上下文预设行

struct ContextPromptRowView: View {
    let prompt: ContextPrompt
    let isActive: Bool
    let canDelete: Bool
    let onActivate: () -> Void
    let onEdit: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    private var subtitle: String {
        if let firstLine = prompt.content.split(separator: "\n").first.map(String.init),
            !firstLine.isEmpty
        {
            return firstLine
        }
        return prompt.category.displayName
    }

    var body: some View {
        SettingsListRow(
            title: prompt.name,
            subtitle: subtitle,
            isEmphasized: isActive,
            leading: {
                Image(systemName: prompt.icon ?? prompt.category.iconName)
                    .font(.system(size: 15))
                    .foregroundStyle(Color(hex: prompt.iconColor ?? "#007AFF") ?? .accentColor)
                    .frame(width: 24)
            },
            trailing: { _ in
                HStack(spacing: 10) {
                    Group {
                        if isActive {
                            Text("当前")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.green)
                        } else {
                            Button("启用", action: onActivate)
                                .buttonStyle(.borderedProminent)
                                .controlSize(.mini)
                        }
                    }
                    .frame(width: 52, alignment: .trailing)

                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                            .frame(width: 14, height: 14)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("编辑")

                    Button(action: onDuplicate) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 12))
                            .frame(width: 14, height: 14)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("复制")

                    Group {
                        if canDelete {
                            Button(action: onDelete) {
                                Image(systemName: "trash")
                                    .font(.system(size: 12))
                                    .frame(width: 14, height: 14)
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.red.opacity(0.7))
                            .help("删除")
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: 14, height: 14)
                }
            }
        )
    }
}
