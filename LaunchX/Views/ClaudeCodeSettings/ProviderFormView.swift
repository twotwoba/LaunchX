import SwiftUI

/// Provider 添加/编辑表单（统一 6 个 AI CLI）
struct ProviderFormView: View {
    @Binding var isPresented: Bool
    @StateObject private var service = ClaudeProviderService.shared
    var editingProvider: ClaudeProvider?
    var target: AppTarget = .claude

    // MARK: - 表单状态

    @State private var name: String = ""
    @State private var apiKey: String = ""
    @State private var showApiKey: Bool = false
    @State private var baseUrl: String = ""
    @State private var model: String = ""
    @State private var contextWindow: String = ""
    @State private var maxTokens: String = ""
    @State private var category: ClaudeProviderCategory = .thirdParty
    @State private var wireAPI: ProviderWireAPI = .chatCompletions
    @State private var apps: Set<AppTarget> = []
    @State private var showError = false
    @State private var errorMessage = ""

    private var allowedTargets: [AppTarget] {
        // Claude / Codex 使用各自的固定协议，wireAPI 只影响其余 CLI
        AppTarget.allCases.filter {
            $0 == .claude || $0 == .codex || $0.wireAPIs.contains(wireAPI)
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !baseUrl.trimmingCharacters(in: .whitespaces).isEmpty
            && !model.trimmingCharacters(in: .whitespaces).isEmpty
            && !apps.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    basicInfoSection
                    Divider()
                    apiConfigSection
                    Divider()
                    modelConfigSection
                    Divider()
                    targetSection
                    Divider()
                    previewSection
                }
                .padding(20)
            }

            Divider()
            actionBar
        }
        .frame(width: 560, height: 640)
        .onAppear(perform: loadInitialValues)
        .onChange(of: wireAPI) { _, newValue in
            let allowed = Set(AppTarget.allCases.filter {
                $0 == .claude || $0 == .codex || $0.wireAPIs.contains(newValue)
            })
            apps = apps.intersection(allowed)
            if apps.isEmpty, let first = allowed.first {
                apps = [first]
            }
        }
        .alert("保存失败", isPresented: $showError) {
            Button("确定", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    private func loadInitialValues() {
        if let provider = editingProvider {
            name = provider.name
            apiKey = provider.apiKey ?? ""
            baseUrl = provider.baseUrl ?? ""
            model = provider.model ?? ""
            contextWindow = provider.settingsConfig["CONTEXT_WINDOW"] ?? ""
            maxTokens = provider.settingsConfig["MAX_TOKENS"] ?? ""
            category = provider.category
            wireAPI = provider.wireAPI
            apps = provider.apps
        } else {
            name = ""
            baseUrl = ""
            model = ""
            category = .thirdParty
            wireAPI = target == .claude ? .anthropicMessages : (target == .codex ? .responses : .chatCompletions)
            apps = [target]
        }
    }

    // MARK: - 标题栏

    private var titleBar: some View {
        HStack(spacing: 8) {
            Image(systemName: target.iconName)
                .font(.system(size: 14))
                .foregroundColor(.accentColor)
            Text(editingProvider != nil ? "编辑 Provider" : "添加 Provider")
                .font(.system(size: 15, weight: .semibold))
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    // MARK: - 基本信息

    private var basicInfoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("基本信息", icon: "info.circle")

            HStack(spacing: 12) {
                Text("名称")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 90, alignment: .trailing)
                TextField("例如：OpenRouter", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
            }

            HStack(alignment: .top, spacing: 12) {
                Text("分类")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 90, alignment: .trailing)
                    .padding(.top, 4)
                Picker("", selection: $category) {
                    ForEach(ClaudeProviderCategory.allCases, id: \.self) { cat in
                        HStack(spacing: 6) {
                            Image(systemName: cat.iconName)
                                .font(.system(size: 11))
                            Text(cat.displayName)
                        }
                        .tag(cat)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - API 配置

    private var apiConfigSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("API 配置", icon: "key.fill")

            HStack(spacing: 12) {
                Text("API Key")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 90, alignment: .trailing)
                HStack {
                    if showApiKey {
                        TextField("可留空（本地 / 无鉴权端点）", text: $apiKey)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))
                    } else {
                        SecureField("可留空（本地 / 无鉴权端点）", text: $apiKey)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))
                    }
                    Button(action: { showApiKey.toggle() }) {
                        Image(systemName: showApiKey ? "eye.slash" : "eye")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .frame(width: 24)
                }
            }

            HStack(spacing: 12) {
                Text("Base URL")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 90, alignment: .trailing)
                TextField("https://api.example.com/v1", text: $baseUrl)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
            }
        }
    }

    // MARK: - 模型配置

    private var modelConfigSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("模型配置", icon: "cpu")

            HStack(spacing: 12) {
                Text("Model")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 90, alignment: .trailing)
                TextField("claude-sonnet-4-5 / gpt-5 / qwen3-coder", text: $model)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
            }

            HStack(spacing: 12) {
                Text("Wire API")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 90, alignment: .trailing)
                Picker("", selection: $wireAPI) {
                    ForEach(ProviderWireAPI.allCases) { wire in
                        Text(wire.displayName).tag(wire)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 240, alignment: .leading)
                Spacer()
            }

            HStack(spacing: 12) {
                Text("Context")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 90, alignment: .trailing)
                TextField("200000", text: $contextWindow)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 110)
                Text("Max tokens")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                TextField("8192", text: $maxTokens)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 90)
                Spacer()
            }
        }
    }

    // MARK: - 目标 CLI

    private var targetSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("应用到", icon: "square.stack.3d.up")
            AppTargetPickerView(apps: $apps, allowedTargets: allowedTargets)
                .padding(.leading, 102)
            Text("Claude / Codex 使用各自固定协议；其余 CLI 仅显示支持 \(wireAPI.shortName) 的项")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .padding(.leading, 102)
        }
    }

    // MARK: - 原生配置预览

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("写入预览", icon: "terminal")

            VStack(alignment: .leading, spacing: 4) {
                previewRow("Claude", shows: apps.contains(.claude),
                           value: "ANTHROPIC_BASE_URL=\(display(baseUrl)) · ANTHROPIC_MODEL=\(display(model))")
                previewRow("Codex", shows: apps.contains(.codex),
                           value: "[model_providers.*] base_url=\(display(baseUrl)) · wire_api=responses")
                previewRow("OpenCode", shows: apps.contains(.opencode),
                           value: "providers.\(editingProvider?.providerID ?? "launchx-…") · \(wireAPI.shortName)")
                previewRow("Grok Build", shows: apps.contains(.grok),
                           value: "[model.\"launchx-…\"] api_backend=\(wireAPI.shortName)")
                previewRow("Hermes", shows: apps.contains(.hermes),
                           value: "model.provider=custom · api_mode=\(wireAPI.shortName)")
                previewRow("Pi", shows: apps.contains(.pi),
                           value: "providers.launchx-… · api=\(wireAPI.shortName)")
            }
            .padding(10)
            .background(Color(nsColor: .textBackgroundColor))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 0.5)
            )
        }
    }

    // MARK: - 底部操作栏

    private var actionBar: some View {
        HStack {
            Spacer()
            Button("取消") { isPresented = false }
                .keyboardShortcut(.cancelAction)
            Button(editingProvider != nil ? "保存" : "添加") {
                saveProvider()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!canSave)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - 辅助组件

    private func sectionHeader(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundColor(.accentColor)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
        }
    }

    private func previewRow(_ title: String, shows: Bool, value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Circle()
                .fill(shows ? Color.green : Color.secondary.opacity(0.3))
                .frame(width: 5, height: 5)
                .padding(.top, 4)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .frame(width: 66, alignment: .leading)
            Text(value)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(shows ? .primary : .secondary)
                .lineLimit(2)
        }
    }

    private func display(_ value: String) -> String {
        value.isEmpty ? "（未设置）" : value
    }

    // MARK: - 保存

    private func saveProvider() {
        var config = editingProvider?.settingsConfig ?? [:]

        let genericKeys = ["API_KEY", "BASE_URL", "MODEL", "CONTEXT_WINDOW", "MAX_TOKENS"]
        for key in genericKeys { config.removeValue(forKey: key) }

        let claudeKeys = [
            "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_API_KEY", "ANTHROPIC_BASE_URL",
            "ANTHROPIC_MODEL", "ANTHROPIC_SMALL_FAST_MODEL",
        ]
        if apps.contains(.claude) {
            let key = apiKey.trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { config["ANTHROPIC_AUTH_TOKEN"] = key }
            if !baseUrl.isEmpty { config["ANTHROPIC_BASE_URL"] = baseUrl }
            if !model.isEmpty {
                config["ANTHROPIC_MODEL"] = model
                config["ANTHROPIC_SMALL_FAST_MODEL"] = model
            }
        } else {
            for key in claudeKeys { config.removeValue(forKey: key) }
        }

        let codexKeys = ["CODEX_API_KEY", "CODEX_BASE_URL", "CODEX_MODEL"]
        if apps.contains(.codex) {
            let key = apiKey.trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { config["CODEX_API_KEY"] = key }
            if !baseUrl.isEmpty { config["CODEX_BASE_URL"] = baseUrl }
            if !model.isEmpty { config["CODEX_MODEL"] = model }
        } else {
            for key in codexKeys { config.removeValue(forKey: key) }
        }

        if !apiKey.isEmpty { config["API_KEY"] = apiKey }
        if !baseUrl.isEmpty { config["BASE_URL"] = baseUrl }
        if !model.isEmpty { config["MODEL"] = model }
        if !contextWindow.isEmpty { config["CONTEXT_WINDOW"] = contextWindow }
        if !maxTokens.isEmpty { config["MAX_TOKENS"] = maxTokens }

        do {
            if let existing = editingProvider {
                var updated = existing
                updated.name = name
                updated.settingsConfig = config
                updated.category = category
                updated.wireAPI = wireAPI
                updated.apps = apps
                updated.currentApps = updated.currentApps.intersection(apps)
                try service.updateProvider(updated)
            } else {
                let provider = ClaudeProvider(
                    name: name,
                    settingsConfig: config,
                    category: category,
                    apps: apps,
                    wireAPI: wireAPI
                )
                try service.addProvider(provider)
            }
            isPresented = false
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }
}
