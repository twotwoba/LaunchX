import Carbon
import Combine
import SwiftUI
import UniformTypeIdentifiers


struct ToolsSettingsView: View {
    @StateObject private var viewModel = ToolsViewModel()
    @State private var searchText = ""
    @State private var isDragTargeted = false
    @FocusState private var focusedField: UUID?
    @State private var webLinkEditMode: WebLinkEditMode? = nil

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "工具管理",
                subtitle: "拖拽应用或文件夹到窗口即可添加"
            ) {
                SettingsSidebarIcon(systemName: "wrench.and.screwdriver", color: .gray, size: 24)
            } trailing: {
                Menu {
                    Button("添加应用或文件夹…") { viewModel.showFilePicker() }
                    Button("添加网页直达…") { webLinkEditMode = .add }
                } label: {
                    Label("添加", systemImage: "plus")
                        .font(.system(size: 12))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            HStack(spacing: 8) {
                SettingsSearchField("搜索工具", text: $searchText)

                Text("\(viewModel.tools.count) 项")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, SettingsMetrics.panePadding)
            .padding(.vertical, 10)

            Divider()

            if viewModel.tools.isEmpty {
                emptyStateView
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
                        columnLegend
                        appSection
                        webLinkSection
                        utilitySection
                        systemCommandSection
                    }
                    .padding(SettingsMetrics.panePadding)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .simultaneousGesture(
            TapGesture().onEnded {
                focusedField = nil
            }
        )
        .onDrop(of: [.fileURL], isTargeted: $isDragTargeted) { providers in
            viewModel.handleDrop(providers)
        }
        .overlay(
            RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                .strokeBorder(
                    isDragTargeted ? Color.accentColor : Color.clear,
                    style: StrokeStyle(lineWidth: 2, dash: [6, 4])
                )
                .padding(8)
                .allowsHitTesting(false)
        )
        .sheet(item: $webLinkEditMode) { mode in
            switch mode {
            case .add:
                WebLinkEditorSheet(
                    isPresented: Binding(
                        get: { webLinkEditMode != nil },
                        set: { if !$0 { webLinkEditMode = nil } }
                    ),
                    existingTool: nil,
                    onSave: { tool in
                        viewModel.addTool(tool)
                    }
                )
            case .edit(let tool):
                WebLinkEditorSheet(
                    isPresented: Binding(
                        get: { webLinkEditMode != nil },
                        set: { if !$0 { webLinkEditMode = nil } }
                    ),
                    existingTool: tool,
                    onSave: { updatedTool in
                        viewModel.updateTool(updatedTool)
                    }
                )
            }
        }
    }

    // MARK: - 列表分区

    private var columnLegend: some View {
        HStack(spacing: ToolRowMetrics.columnSpacing) {
            Text("名称")
                .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
            Text("别名")
                .frame(width: ToolRowMetrics.aliasWidth, alignment: .leading)
            Text("快捷键")
                .frame(width: ToolRowMetrics.hotKeyWidth, alignment: .center)
            Text("进入扩展")
                .frame(width: ToolRowMetrics.extensionHotKeyWidth, alignment: .center)
            Text("启用")
                .frame(width: ToolRowMetrics.toggleWidth, alignment: .center)
            Color.clear
                .frame(width: ToolRowMetrics.deleteWidth)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
    }

    private var appSection: some View {
        toolSection(
            title: "自定义",
            count: viewModel.appTools.count,
            isExpanded: $viewModel.appExpanded,
            onAdd: { viewModel.showFilePicker() },
            tools: filteredAppTools,
            emptyHint: "点击 + 添加应用或文件夹"
        )
    }

    private var webLinkSection: some View {
        toolSection(
            title: "网页直达",
            count: viewModel.webLinkTools.count,
            isExpanded: $viewModel.webLinkExpanded,
            onAdd: { webLinkEditMode = .add },
            tools: filteredWebLinkTools,
            emptyHint: "点击 + 添加网页直达"
        )
    }

    private var utilitySection: some View {
        toolSection(
            title: "实用工具",
            count: viewModel.utilityTools.count,
            isExpanded: $viewModel.utilityExpanded,
            onAdd: nil,
            tools: filteredUtilityTools,
            emptyHint: "暂无实用工具"
        )
    }

    private var systemCommandSection: some View {
        toolSection(
            title: "系统命令",
            count: viewModel.systemCommandTools.count,
            isExpanded: $viewModel.systemCommandExpanded,
            onAdd: nil,
            tools: filteredSystemCommandTools,
            emptyHint: "暂无系统命令"
        )
    }

    private func toolSection(
        title: String,
        count: Int,
        isExpanded: Binding<Bool>,
        onAdd: (() -> Void)?,
        tools: [ToolItem],
        emptyHint: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SettingsCardHeaderRow {
                ToolSectionCardHeader(title: title, count: count, isExpanded: isExpanded)
            } accessory: {
                if let onAdd {
                    Button(action: onAdd) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("添加")
                }
            }

            if isExpanded.wrappedValue {
                SettingsCardSurface(contentPadding: .settingsCardList) {
                    if tools.isEmpty {
                        if let onAdd, searchText.isEmpty {
                            SettingsCardActionRow(emptyHint, action: onAdd)
                        } else {
                            HStack {
                                Text(searchText.isEmpty ? emptyHint : "没有匹配的工具")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 8)
                            }
                            .padding(.horizontal, SettingsMetrics.listRowHorizontal)
                            .padding(.vertical, SettingsMetrics.listRowVertical)
                        }
                    } else {
                        ForEach(Array(tools.enumerated()), id: \.element.id) { index, tool in
                            if index > 0 {
                                SettingsCardDivider(
                                    leadingInset: SettingsMetrics.listRowHorizontal)
                            }

                            ToolItemRow(
                                tool: binding(for: tool),
                                viewModel: viewModel,
                                focusedField: $focusedField,
                                onEdit: tool.type == .webLink
                                    ? { webLinkEditMode = .edit(tool) } : nil
                            )
                        }
                    }
                }
            }
        }
    }

    // MARK: - 辅助视图

    private var emptyStateView: some View {
        SettingsEmptyState(
            systemImage: "plus.square.dashed",
            title: "拖拽应用或文件夹到此处",
            message: "或点击右上角「添加」按钮"
        ) {
            HStack(spacing: 12) {
                Button("添加应用") {
                    viewModel.showFilePicker()
                }
                .buttonStyle(.borderedProminent)

                Button("添加网页") {
                    webLinkEditMode = .add
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 过滤方法

    private func filterTools(_ tools: [ToolItem]) -> [ToolItem] {
        if searchText.isEmpty { return tools }
        let lowercased = searchText.lowercased()
        return tools.filter { tool in
            tool.name.lowercased().contains(lowercased)
                || (tool.alias?.lowercased().contains(lowercased) ?? false)
                || (tool.path?.lowercased().contains(lowercased) ?? false)
                || (tool.url?.lowercased().contains(lowercased) ?? false)
        }
    }

    private var filteredAppTools: [ToolItem] {
        filterTools(viewModel.appTools)
    }

    private var filteredWebLinkTools: [ToolItem] {
        filterTools(viewModel.webLinkTools)
    }

    private var filteredUtilityTools: [ToolItem] {
        filterTools(viewModel.utilityTools)
    }

    private var filteredSystemCommandTools: [ToolItem] {
        filterTools(viewModel.systemCommandTools)
    }

    private func binding(for tool: ToolItem) -> Binding<ToolItem> {
        Binding(
            get: {
                viewModel.tools.first { $0.id == tool.id } ?? tool
            },
            set: { newValue in
                viewModel.updateTool(newValue)
            }
        )
    }
}

// MARK: - 分区卡片标题 / 列宽

/// 工具列表的列宽定义，图例与行共用，避免对齐漂移。
enum ToolRowMetrics {
    static let aliasWidth: CGFloat = 70
    static let hotKeyWidth: CGFloat = 130
    static let extensionHotKeyWidth: CGFloat = 130
    static let toggleWidth: CGFloat = 44
    static let deleteWidth: CGFloat = 30
    static let columnSpacing: CGFloat = 12
}

struct ToolSectionCardHeader: View {
    let title: String
    let count: Int
    @Binding var isExpanded: Bool

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 12)

                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                Text("\(count)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
