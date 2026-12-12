import Combine
import CoreServices
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Search Settings View

struct SearchSettingsView: View {
    @StateObject private var viewModel = SearchSettingsViewModel()

    var body: some View {
        HSplitView {
            sidebar
                .frame(minWidth: 180, maxWidth: 200)

            VStack(spacing: 0) {
                switch viewModel.selectedSection {
                case .documentSearch:
                    DocumentSearchSettingsView(viewModel: viewModel)
                case .appSearch:
                    AppSearchSettingsView(viewModel: viewModel)
                case .systemSettings:
                    SystemSettingsSearchSettingsView()
                case .exclusions:
                    ExclusionsSettingsView(viewModel: viewModel)
                case .appExclusions:
                    AppExclusionsSettingsView(viewModel: viewModel)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var sidebar: some View {
        SettingsSidebarContainer {
            SettingsSidebarSectionHeader(title: "搜索设置")

            SettingsSidebarItem(
                title: "文档搜索",
                isSelected: viewModel.selectedSection == .documentSearch,
                action: { viewModel.selectedSection = .documentSearch },
                leading: { SettingsSidebarIcon(systemName: "doc.text", color: .orange) }
            )

            SettingsSidebarItem(
                title: "应用搜索",
                isSelected: viewModel.selectedSection == .appSearch,
                action: { viewModel.selectedSection = .appSearch },
                leading: { SettingsSidebarIcon(systemName: "app.badge", color: .blue) }
            )

            SettingsSidebarSectionHeader(title: "系统集成")

            SettingsSidebarItem(
                title: "系统设置搜索",
                isSelected: viewModel.selectedSection == .systemSettings,
                action: { viewModel.selectedSection = .systemSettings },
                leading: { SettingsSidebarIcon(systemName: "gearshape", color: .gray) }
            )

            SettingsSidebarSectionHeader(title: "隐私设置")

            SettingsSidebarItem(
                title: "文档排除",
                isSelected: viewModel.selectedSection == .exclusions,
                action: { viewModel.selectedSection = .exclusions },
                leading: { SettingsSidebarIcon(systemName: "doc.badge.ellipsis", color: .purple) }
            )

            SettingsSidebarItem(
                title: "应用排除",
                isSelected: viewModel.selectedSection == .appExclusions,
                action: { viewModel.selectedSection = .appExclusions },
                leading: { SettingsSidebarIcon(systemName: "app.badge.checkmark", color: .red) }
            )

            Spacer(minLength: 0)
        }
    }
}

// MARK: - Document Search Settings

struct DocumentSearchSettingsView: View {
    @ObservedObject var viewModel: SearchSettingsViewModel

    @State private var documentCount = 0
    @State private var appCount = 0
    @State private var fileCount = 0
    @State private var lastIndexTime: Date?
    @State private var indexingDuration: Double = 0

    private static let statusDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "文档搜索",
                subtitle: "搜索范围决定文档索引的目录"
            ) {
                SettingsSidebarIcon(systemName: "doc.text", color: .orange, size: 24)
            } trailing: {
                Button("恢复默认") {
                    viewModel.resetDocumentScopes()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            SettingsPaneScroll {
                SettingsCard("搜索范围", contentPadding: .settingsCardList) {
                    if viewModel.documentScopes.isEmpty {
                        SettingsEmptyState(
                            systemImage: "folder.badge.questionmark",
                            title: "尚未添加搜索目录"
                        )
                    } else {
                        ForEach(Array(viewModel.documentScopes.enumerated()), id: \.element) {
                            index, scope in
                            if index > 0 {
                                SettingsCardDivider(
                                    leadingInset: SettingsMetrics.listRowHorizontal)
                            }

                            SettingsListRow(
                                title: scope.replacingOccurrences(
                                    of: NSHomeDirectory(), with: "~"),
                                leading: {
                                    Image(systemName: folderIcon(for: scope))
                                        .font(.system(size: 14))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20)
                                },
                                trailing: { _ in
                                    Button {
                                        viewModel.removeDocumentScope(scope)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12))
                                    }
                                    .buttonStyle(.borderless)
                                    .foregroundStyle(.secondary)
                                    .help("移除")
                                }
                            )
                        }

                        SettingsCardDivider(leadingInset: SettingsMetrics.listRowHorizontal)
                    }

                    SettingsCardActionRow("添加文件夹") {
                        viewModel.addDocumentScope()
                    }
                }

                SettingsCard("索引") {
                    SettingsCardRow(
                        "已索引内容",
                        subtitle:
                            "\(documentCount) 篇文档 · \(appCount) 个应用 · \(fileCount) 个文件"
                    ) {
                        Button("重建索引") {
                            viewModel.rebuildSpotlightIndex()
                            refreshStatistics()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    SettingsCardDivider()

                    SettingsCardRow("索引状态", subtitle: statusText) {
                        Button("索引检查") {
                            refreshStatistics()
                            viewModel.checkIndexStatus()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                SettingsFootnote(
                    "勿添加系统文档路径，过大的搜索范围会消耗更多电脑资源。可添加 APFS 及扩展日志格式的外置磁盘路径。",
                    kind: .tip
                )
            }
        }
        .onAppear {
            refreshStatistics()
        }
    }

    private var statusText: String {
        guard let lastIndexTime else {
            return "尚未建立索引"
        }
        let time = Self.statusDateFormatter.string(from: lastIndexTime)
        return "上次更新 \(time) · 耗时 \(String(format: "%.2f", indexingDuration))s"
    }

    private func refreshStatistics() {
        let engine = SearchEngine.shared
        documentCount = engine.totalCount
        appCount = engine.appsCount
        fileCount = engine.filesCount
        lastIndexTime = engine.lastIndexTime
        indexingDuration = engine.indexingDuration
    }

    private func folderIcon(for path: String) -> String {
        if path.contains("Downloads") { return "arrow.down.circle" }
        if path.contains("Documents") { return "doc.circle" }
        if path.contains("Desktop") { return "desktopcomputer" }
        if path.contains("dev") { return "folder" }
        return "folder"
    }
}

// MARK: - App Search Settings

struct AppSearchSettingsView: View {
    @ObservedObject var viewModel: SearchSettingsViewModel

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "应用搜索",
                subtitle: "选择参与应用搜索的目录"
            ) {
                SettingsSidebarIcon(systemName: "app.badge", color: .blue, size: 24)
            } trailing: {
                Button("恢复默认") {
                    viewModel.resetAppScopes()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            SettingsPaneScroll {
                SettingsCard("应用搜索范围", contentPadding: .settingsCardList) {
                    if viewModel.appScopes.isEmpty {
                        SettingsEmptyState(
                            systemImage: "folder.badge.questionmark",
                            title: "尚未添加应用目录"
                        )
                    } else {
                        ForEach(Array(viewModel.appScopes.enumerated()), id: \.element) {
                            index, scope in
                            if index > 0 {
                                SettingsCardDivider(
                                    leadingInset: SettingsMetrics.listRowHorizontal)
                            }

                            SettingsListRow(
                                title: scope.replacingOccurrences(
                                    of: NSHomeDirectory(), with: "~"),
                                leading: {
                                    Image(systemName: "app.badge")
                                        .font(.system(size: 14))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20)
                                },
                                trailing: { _ in
                                    Button {
                                        viewModel.removeAppScope(scope)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12))
                                    }
                                    .buttonStyle(.borderless)
                                    .foregroundStyle(.secondary)
                                    .help("移除")
                                }
                            )
                        }

                        SettingsCardDivider(leadingInset: SettingsMetrics.listRowHorizontal)
                    }

                    SettingsCardActionRow("添加目录") {
                        viewModel.addAppScope()
                    }
                }
            }
        }
    }
}

// MARK: - Exclusions Settings

struct ExclusionsSettingsView: View {
    @ObservedObject var viewModel: SearchSettingsViewModel

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "搜索排除",
                subtitle: "被排除的内容不会进入索引与搜索结果"
            ) {
                SettingsSidebarIcon(systemName: "doc.badge.ellipsis", color: .purple, size: 24)
            } trailing: {
                Menu {
                    Button("路径") { viewModel.addExcludedPath() }
                    Button("文档后缀") { viewModel.addExcludedExtension() }
                    Button("文件夹名称") { viewModel.addExcludedFolderName() }
                } label: {
                    Label("添加", systemImage: "plus")
                        .font(.system(size: 12))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            SettingsPaneScroll {
                exclusionCard(
                    title: "按路径排除",
                    count: viewModel.excludedPaths.count,
                    addTitle: "添加排除路径",
                    add: { viewModel.addExcludedPath() }
                ) {
                    if viewModel.excludedPaths.isEmpty {
                        SettingsEmptyState(
                            systemImage: "folder.badge.minus", title: "没有排除的路径")
                    } else {
                        ForEach(Array(viewModel.excludedPaths.enumerated()), id: \.element) {
                            index, path in
                            if index > 0 {
                                SettingsCardDivider(
                                    leadingInset: SettingsMetrics.listRowHorizontal)
                            }

                            exclusionRow(
                                title: path.replacingOccurrences(
                                    of: NSHomeDirectory(), with: "~"),
                                icon: "folder.badge.minus",
                                remove: { viewModel.removeExcludedPath(path) }
                            )
                        }
                    }
                }

                exclusionCard(
                    title: "按后缀排除",
                    count: viewModel.excludedExtensions.count,
                    addTitle: "添加排除后缀",
                    add: { viewModel.addExcludedExtension() }
                ) {
                    if viewModel.excludedExtensions.isEmpty {
                        SettingsEmptyState(
                            systemImage: "doc.badge.minus", title: "没有排除的文件后缀")
                    } else {
                        ForEach(Array(viewModel.excludedExtensions.enumerated()), id: \.element) {
                            index, fileExtension in
                            if index > 0 {
                                SettingsCardDivider(
                                    leadingInset: SettingsMetrics.listRowHorizontal)
                            }

                            exclusionRow(
                                title: ".\(fileExtension)",
                                icon: "doc.badge.minus",
                                remove: { viewModel.removeExcludedExtension(fileExtension) }
                            )
                        }
                    }
                }

                exclusionCard(
                    title: "按文件夹名称排除",
                    count: viewModel.excludedFolderNames.count,
                    addTitle: "添加排除文件夹名称",
                    add: { viewModel.addExcludedFolderName() }
                ) {
                    if viewModel.excludedFolderNames.isEmpty {
                        SettingsEmptyState(
                            systemImage: "folder.badge.minus", title: "没有排除的文件夹名称")
                    } else {
                        ForEach(
                            Array(viewModel.excludedFolderNames.enumerated()), id: \.element
                        ) { index, name in
                            if index > 0 {
                                SettingsCardDivider(
                                    leadingInset: SettingsMetrics.listRowHorizontal)
                            }

                            exclusionRow(
                                title: name,
                                icon: "folder.badge.minus",
                                remove: { viewModel.removeExcludedFolderName(name) }
                            )
                        }
                    }
                }

                SettingsFootnote("排除规则只影响搜索结果，不会删除或修改任何文件。")
            }
        }
    }

    private func exclusionCard<Rows: View>(
        title: String,
        count: Int,
        addTitle: String,
        add: @escaping () -> Void,
        @ViewBuilder rows: () -> Rows
    ) -> some View {
        SettingsCard(
            title,
            contentPadding: .settingsCardList,
            accessory: {
                Text("\(count)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            }
        ) {
            rows()
            SettingsCardDivider(leadingInset: SettingsMetrics.listRowHorizontal)
            SettingsCardActionRow(addTitle, action: add)
        }
    }

    private func exclusionRow(title: String, icon: String, remove: @escaping () -> Void)
        -> some View
    {
        SettingsListRow(
            title: title,
            leading: {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            },
            trailing: { _ in
                Button(action: remove) {
                    Image(systemName: "trash")
                        .font(.system(size: 12))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("移除")
            }
        )
    }
}

// MARK: - View Model

class SearchSettingsViewModel: ObservableObject {
    enum Section {
        case documentSearch
        case appSearch
        case systemSettings
        case exclusions
        case appExclusions
    }

    @Published var selectedSection: Section = .documentSearch
    @Published var documentScopes: [String] = []
    @Published var appScopes: [String] = []
    @Published var excludedPaths: [String] = []
    @Published var excludedExtensions: [String] = []
    @Published var excludedFolderNames: [String] = []
    @Published var excludedApps: Set<String> = []  // 存储被排除的 APP 路径
    @Published var allApps: [AppInfo] = []  // 所有已索引的 APP

    private var config: SearchConfig

    struct AppInfo: Identifiable, Comparable {
        let id: String  // 路径作为唯一标识
        let name: String
        let path: String
        let icon: NSImage

        static func < (lhs: AppInfo, rhs: AppInfo) -> Bool {
            lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    init() {
        self.config = SearchConfig.load()
        loadFromConfig()
        loadAllApps()
    }

    private func loadFromConfig() {
        documentScopes = config.documentScopes
        appScopes = config.appScopes
        excludedPaths = config.excludedPaths
        excludedExtensions = config.excludedExtensions
        excludedFolderNames = config.excludedFolderNames
        excludedApps = config.excludedApps
    }

    private func loadAllApps() {
        // 从应用目录获取所有 APP，使用本地化名称
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var apps: [AppInfo] = []

            // 使用配置中的应用搜索范围，保持与搜索一致
            var appDirectories = self?.appScopes ?? []

            // 添加用户应用目录
            let userApps = NSHomeDirectory() + "/Applications"
            if FileManager.default.fileExists(atPath: userApps)
                && !appDirectories.contains(userApps)
            {
                appDirectories.append(userApps)
            }

            for directory in appDirectories {
                let url = URL(fileURLWithPath: directory)
                guard
                    let contents = try? FileManager.default.contentsOfDirectory(
                        at: url,
                        includingPropertiesForKeys: [.isApplicationKey],
                        options: [.skipsHiddenFiles]
                    )
                else { continue }

                for appURL in contents {
                    if appURL.pathExtension == "app" {
                        // Filter out apps without custom icons (system services)
                        if !(self?.appHasCustomIcon(at: appURL.path) ?? false) {
                            continue
                        }

                        // 获取本地化名称
                        let name = FileManager.default.getAppDisplayName(at: appURL.path)
                        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
                        icon.size = NSSize(width: 24, height: 24)
                        apps.append(
                            AppInfo(
                                id: appURL.path,
                                name: name,
                                path: appURL.path,
                                icon: icon
                            ))
                    }
                }
            }

            // 确保核心应用即使不在搜索目录中，也会显示在列表中
            for path in SearchConfig.coreApps.keys {
                if !apps.contains(where: { $0.path == path })
                    && FileManager.default.fileExists(atPath: path)
                {
                    let name = FileManager.default.getAppDisplayName(at: path)
                    let icon = NSWorkspace.shared.icon(forFile: path)
                    icon.size = NSSize(width: 24, height: 24)
                    apps.append(
                        AppInfo(
                            id: path,
                            name: name,
                            path: path,
                            icon: icon
                        ))
                }
            }

            apps.sort()

            DispatchQueue.main.async {
                self?.allApps = apps
            }
        }
    }

    /// Check if an app has a custom icon defined in Info.plist
    /// Apps without icons (like system services in /System/Library/CoreServices/) return false
    private func appHasCustomIcon(at path: String) -> Bool {
        let infoPlistPath = path + "/Contents/Info.plist"
        guard let infoPlistData = FileManager.default.contents(atPath: infoPlistPath),
            let plist = try? PropertyListSerialization.propertyList(
                from: infoPlistData, format: nil)
                as? [String: Any]
        else {
            return false
        }

        // Check for CFBundleIconFile or CFBundleIconName
        if let iconFile = plist["CFBundleIconFile"] as? String, !iconFile.isEmpty {
            return true
        }
        if let iconName = plist["CFBundleIconName"] as? String, !iconName.isEmpty {
            return true
        }

        return false
    }

    private func saveConfig() {
        config.documentScopes = documentScopes
        config.appScopes = appScopes
        config.excludedPaths = excludedPaths
        config.excludedExtensions = excludedExtensions
        config.excludedFolderNames = excludedFolderNames
        config.excludedApps = excludedApps
        config.save()

        // Notify SearchEngine to update config without reindexing
        NotificationCenter.default.post(name: .searchConfigDidUpdate, object: config)
    }

    /// 保存配置并触发重新索引（仅在搜索范围变化时调用）
    private func saveConfigAndReindex() {
        saveConfig()
        loadAllApps()
        // Notify SearchEngine to reload
        NotificationCenter.default.post(name: .searchConfigDidChange, object: config)
    }

    // MARK: - Document Scopes

    func addDocumentScope() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "选择文件夹进入文档的搜索范围"

        if panel.runModal() == .OK {
            for url in panel.urls {
                let path = url.path
                if !documentScopes.contains(path) {
                    documentScopes.append(path)
                }
            }
            saveConfigAndReindex()
        }
    }

    func removeDocumentScope(_ scope: String) {
        documentScopes.removeAll { $0 == scope }
        saveConfigAndReindex()
    }

    func resetDocumentScopes() {
        documentScopes = SearchConfig.defaultDocumentScopes
        saveConfigAndReindex()
    }

    func rebuildSpotlightIndex() {
        let alert = NSAlert()
        alert.messageText = "重建搜索索引"
        alert.informativeText = "这将重建 LaunchX 的搜索索引。确定继续吗？"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "重建")
        alert.addButton(withTitle: "取消")

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            // Trigger re-indexing
            let config = SearchConfig.load()
            NotificationCenter.default.post(name: .searchConfigDidChange, object: config)

            // Show confirmation
            let confirmAlert = NSAlert()
            confirmAlert.messageText = "索引重建已开始"
            confirmAlert.informativeText = "索引正在后台重建，完成后搜索结果将自动更新。"
            NSApp.activate(ignoringOtherApps: true)
            confirmAlert.runModal()
        }
    }

    @MainActor
    func checkIndexStatus() {
        let engine = SearchEngine.shared
        let alert = NSAlert()
        alert.messageText = "LaunchX 已索引文档数量：\(engine.totalCount)"

        var info = "📊 索引用时：\(String(format: "%.3f", engine.indexingDuration))s"

        if let lastTime = engine.lastIndexTime {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy年MM月dd日 HH:mm:ss"
            info += "\n📅 最后更新时间：\(formatter.string(from: lastTime))"
        }

        info += "\n\n📱 应用数量：\(engine.appsCount)"
        info += "\n📄 文件数量：\(engine.filesCount)"

        alert.informativeText = info
        alert.runModal()
    }

    // MARK: - App Scopes

    func addAppScope() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "选择应用程序文件夹"

        if panel.runModal() == .OK {
            for url in panel.urls {
                let path = url.path
                if !appScopes.contains(path) {
                    appScopes.append(path)
                }
            }
            saveConfigAndReindex()
        }
    }

    func removeAppScope(_ scope: String) {
        appScopes.removeAll { $0 == scope }
        saveConfigAndReindex()
    }

    func resetAppScopes() {
        appScopes = SearchConfig.defaultAppScopes
        saveConfigAndReindex()
    }

    // MARK: - Exclusions

    func addExcludedPath() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "选择要排除的路径"

        if panel.runModal() == .OK {
            for url in panel.urls {
                let path = url.path
                if !excludedPaths.contains(path) {
                    excludedPaths.append(path)
                }
            }
            saveConfig()  // 排除设置不需要重新索引，搜索时过滤
        }
    }

    func removeExcludedPath(_ path: String) {
        excludedPaths.removeAll { $0 == path }
        saveConfig()  // 排除设置不需要重新索引，搜索时过滤
    }

    func addExcludedExtension() {
        let alert = NSAlert()
        alert.messageText = "添加排除的文件后缀"
        alert.informativeText = "输入文件后缀名（不含点号）"
        alert.addButton(withTitle: "添加")
        alert.addButton(withTitle: "取消")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        textField.placeholderString = "例如: log, tmp, bak"
        alert.accessoryView = textField

        if alert.runModal() == .alertFirstButtonReturn {
            let ext = textField.stringValue.trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: ".", with: "")
            if !ext.isEmpty && !excludedExtensions.contains(ext) {
                excludedExtensions.append(ext)
                saveConfig()  // 排除设置不需要重新索引，搜索时过滤
            }
        }
    }

    func removeExcludedExtension(_ ext: String) {
        excludedExtensions.removeAll { $0 == ext }
        saveConfig()  // 排除设置不需要重新索引，搜索时过滤
    }

    func addExcludedFolderName() {
        let alert = NSAlert()
        alert.messageText = "添加排除的文件夹名称"
        alert.informativeText = "输入文件夹名称（会全局排除）"
        alert.addButton(withTitle: "添加")
        alert.addButton(withTitle: "取消")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        textField.placeholderString = "例如: node_modules, .git"
        alert.accessoryView = textField

        if alert.runModal() == .alertFirstButtonReturn {
            let name = textField.stringValue.trimmingCharacters(in: .whitespaces)
            if !name.isEmpty && !excludedFolderNames.contains(name) {
                excludedFolderNames.append(name)
                saveConfig()  // 排除设置不需要重新索引，搜索时过滤
            }
        }
    }

    func removeExcludedFolderName(_ name: String) {
        excludedFolderNames.removeAll { $0 == name }
        saveConfig()  // 排除设置不需要重新索引，搜索时过滤
    }

    // MARK: - App Exclusions

    func toggleAppExclusion(_ appPath: String) {
        // 核心应用不可取消搜索，也不可勾选排除
        if SearchConfig.coreApps.keys.contains(appPath) {
            return
        }

        if excludedApps.contains(appPath) {
            excludedApps.remove(appPath)
        } else {
            excludedApps.insert(appPath)
        }
        saveConfig()  // APP 排除不需要重新索引，只保存配置即可
    }

    func isAppExcluded(_ appPath: String) -> Bool {
        excludedApps.contains(appPath)
    }
}

// MARK: - App Exclusions Settings View

struct AppExclusionsSettingsView: View {
    @ObservedObject var viewModel: SearchSettingsViewModel
    @State private var searchText = ""

    var filteredApps: [SearchSettingsViewModel.AppInfo] {
        if searchText.isEmpty {
            return viewModel.allApps
        }
        return viewModel.allApps.filter {
            // 支持按显示名搜索（如"备忘录"）
            $0.name.localizedCaseInsensitiveContains(searchText)
                // 支持按实际文件名搜索（如"Notes"）
                || (($0.path as NSString).lastPathComponent as NSString)
                    .deletingPathExtension
                    .localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "应用排除",
                subtitle: "取消勾选的应用不会出现在搜索结果中"
            ) {
                SettingsSidebarIcon(systemName: "app.badge.checkmark", color: .red, size: 24)
            } trailing: {
                Text("\(viewModel.excludedApps.count) 个已排除")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                SettingsSearchField("搜索应用", text: $searchText)
            }
            .padding(.horizontal, SettingsMetrics.panePadding)
            .padding(.vertical, 10)

            Divider()

            SettingsPaneScroll {
                SettingsCard("应用", contentPadding: .settingsCardList) {
                    if filteredApps.isEmpty {
                        SettingsEmptyState(
                            systemImage: "magnifyingglass",
                            title: "没有匹配的应用"
                        )
                    } else {
                        ForEach(Array(filteredApps.enumerated()), id: \.element.id) {
                            index, app in
                            if index > 0 {
                                SettingsCardDivider(
                                    leadingInset: SettingsMetrics.listRowHorizontal)
                            }

                            let isExcluded = viewModel.isAppExcluded(app.path)
                            let isCoreApp = SearchConfig.coreApps.keys.contains(app.path)

                            SettingsListRow(
                                title: app.name,
                                subtitle: app.path.replacingOccurrences(
                                    of: NSHomeDirectory(), with: "~"),
                                isDimmed: isExcluded,
                                leading: {
                                    Image(nsImage: app.icon)
                                        .resizable()
                                        .frame(width: 24, height: 24)
                                },
                                trailing: { _ in
                                    Toggle(
                                        "",
                                        isOn: Binding(
                                            get: { !isExcluded },
                                            set: { _ in viewModel.toggleAppExclusion(app.path) }
                                        )
                                    )
                                    .toggleStyle(.checkbox)
                                    .labelsHidden()
                                    .disabled(isCoreApp)
                                    .help(isCoreApp ? "内置应用不可排除" : "勾选后参与搜索")
                                }
                            )
                        }
                    }
                }

                SettingsFootnote("取消勾选的应用将不会出现在搜索结果中。")
            }
        }
    }
}

// MARK: - Notification

extension Notification.Name {
    static let searchConfigDidChange = Notification.Name("searchConfigDidChange")
    static let searchConfigDidUpdate = Notification.Name("searchConfigDidUpdate")
}

#Preview {
    SearchSettingsView()
        .frame(width: 700, height: 520)
}
