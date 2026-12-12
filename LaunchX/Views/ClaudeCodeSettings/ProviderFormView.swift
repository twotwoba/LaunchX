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
    @State private var reasoningModel: String = ""
    @State private var haikuModel: String = ""
    @State private var sonnetModel: String = ""
    @State private var opusModel: String = ""
    @State private var fableModel: String = ""
    @State private var smallFastModel: String = ""
    @State private var extraModels: [String] = []
    @State private var contextWindow: String = ""
    @State private var maxTokens: String = ""
    @State private var category: ClaudeProviderCategory = .thirdParty
    @State private var wireAPI: ProviderWireAPI = .chatCompletions
    @State private var apps: Set<AppTarget> = []
    @State private var showError = false
    @State private var errorMessage = ""

    private var allowedTargets: [AppTarget] {
        // Claude 固定 Anthropic Messages，Codex 固定 OpenAI Responses；
        // OpenCode / Grok / Hermes / Pi 三种协议都支持。
        AppTarget.allCases.filter { $0.wireAPIs.contains(wireAPI) }
    }

    private var showsClaudeRoles: Bool {
        apps.contains(.claude)
    }

    private var showsExtraModels: Bool {
        apps.contains { $0 == .opencode || $0 == .grok || $0 == .hermes || $0 == .pi }
    }

    private var canSave: Bool {
        let hasName = !name.trimmingCharacters(in: .whitespaces).isEmpty
        let needsEndpoint = apps.contains { $0 != .claude && $0 != .codex }
        let hasEndpoint = !needsEndpoint
            || (!baseUrl.trimmingCharacters(in: .whitespaces).isEmpty
                && !model.trimmingCharacters(in: .whitespaces).isEmpty)
        return hasName && !apps.isEmpty && hasEndpoint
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
            let allowed = Set(AppTarget.allCases.filter { $0.wireAPIs.contains(newValue) })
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
            reasoningModel = provider.settingsConfig["ANTHROPIC_REASONING_MODEL"] ?? ""
            haikuModel = provider.settingsConfig["ANTHROPIC_DEFAULT_HAIKU_MODEL"] ?? ""
            sonnetModel = provider.settingsConfig["ANTHROPIC_DEFAULT_SONNET_MODEL"] ?? ""
            opusModel = provider.settingsConfig["ANTHROPIC_DEFAULT_OPUS_MODEL"] ?? ""
            fableModel = provider.settingsConfig["ANTHROPIC_DEFAULT_FABLE_MODEL"] ?? ""
            smallFastModel = provider.settingsConfig["ANTHROPIC_SMALL_FAST_MODEL"] ?? ""
            extraModels = provider.extraModels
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
            AITargetIcon(target: target, size: 16)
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
                if apps.contains(.claude) {
                    Menu {
                        ForEach(["default", "opus", "sonnet", "haiku", "opusplan", "best", "fable"], id: \.self) { alias in
                            Button(alias) { model = alias }
                        }
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary)
                            .frame(width: 20, height: 20)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 24)
                    .help("Claude 模型别名")
                }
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

            if showsClaudeRoles {
                Divider().padding(.vertical, 2)
                Text("Claude 模型别名（可选）")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(.leading, 102)

                roleField("Reasoning", placeholder: "claude-sonnet-4-5", text: $reasoningModel)
                roleField("Haiku", placeholder: "claude-haiku-4-5", text: $haikuModel)
                roleField("Sonnet", placeholder: "claude-sonnet-4-5", text: $sonnetModel)
                roleField("Opus", placeholder: "claude-opus-4-6", text: $opusModel)
                roleField("Fable", placeholder: "claude-fable-5-2", text: $fableModel)
                roleField("Small/Fast", placeholder: "claude-haiku-4-5", text: $smallFastModel)

                Text("主 Model 可直接填 `opusplan`；Opus / Sonnet 字段会覆盖别名解析。")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .padding(.leading, 102)
            }

            if showsExtraModels {
                Divider().padding(.vertical, 2)
                HStack(spacing: 12) {
                    Text("附加模型")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 90, alignment: .trailing)
                    Text("OpenCode / Grok / Hermes / Pi 会同时写入多个模型")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("+ 添加") {
                        extraModels.append("")
                    }
                    .font(.system(size: 11))
                    .controlSize(.small)
                }
                .padding(.leading, 0)

                ForEach(extraModels.indices, id: \.self) { index in
                    HStack(spacing: 12) {
                        Text("Model \(index + 2)")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 90, alignment: .trailing)
                        TextField("额外的模型 ID", text: Binding(
                            get: {
                                extraModels.indices.contains(index) ? extraModels[index] : ""
                            },
                            set: { value in
                                if extraModels.indices.contains(index) {
                                    extraModels[index] = value
                                }
                            }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        Button {
                            if extraModels.indices.contains(index) {
                                extraModels.remove(at: index)
                            }
                        } label: {
                            Image(systemName: "minus.circle")
                                .foregroundColor(.red.opacity(0.7))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func roleField(
        _ label: String,
        placeholder: String,
        text: Binding<String>
    ) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 90, alignment: .trailing)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
        }
    }

    // MARK: - 目标 CLI

    private var targetSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("应用到", icon: "square.stack.3d.up")
            AppTargetPickerView(apps: $apps, allowedTargets: allowedTargets)
                .padding(.leading, 102)
            Text("Claude 仅支持 Anthropic Messages；Codex 仅支持 OpenAI Responses；OpenCode / Grok / Hermes / Pi 三种都支持")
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

        let roleKeys = [
            "ANTHROPIC_REASONING_MODEL", "ANTHROPIC_DEFAULT_HAIKU_MODEL",
            "ANTHROPIC_DEFAULT_SONNET_MODEL", "ANTHROPIC_DEFAULT_OPUS_MODEL",
            "ANTHROPIC_DEFAULT_FABLE_MODEL", "ANTHROPIC_SMALL_FAST_MODEL",
        ]
        for key in roleKeys { config.removeValue(forKey: key) }

        let claudeKeys = [
            "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_API_KEY", "ANTHROPIC_BASE_URL",
            "ANTHROPIC_MODEL",
        ]
        if apps.contains(.claude) {
            let key = apiKey.trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { config["ANTHROPIC_AUTH_TOKEN"] = key }
            if !baseUrl.isEmpty { config["ANTHROPIC_BASE_URL"] = baseUrl }
            if !model.isEmpty { config["ANTHROPIC_MODEL"] = model }

            let roles: [(String, String)] = [
                ("ANTHROPIC_REASONING_MODEL", reasoningModel),
                ("ANTHROPIC_DEFAULT_HAIKU_MODEL", haikuModel),
                ("ANTHROPIC_DEFAULT_SONNET_MODEL", sonnetModel),
                ("ANTHROPIC_DEFAULT_OPUS_MODEL", opusModel),
                ("ANTHROPIC_DEFAULT_FABLE_MODEL", fableModel),
                ("ANTHROPIC_SMALL_FAST_MODEL", smallFastModel),
            ]
            for (key, value) in roles {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { config[key] = trimmed }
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

        let cleanedExtras = extraModels
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != model }

        do {
            if let existing = editingProvider {
                var updated = existing
                updated.name = name
                updated.settingsConfig = config
                updated.category = category
                updated.wireAPI = wireAPI
                updated.apps = apps
                updated.currentApps = updated.currentApps.intersection(apps)
                updated.extraModels = cleanedExtras
                try service.updateProvider(updated)
            } else {
                let provider = ClaudeProvider(
                    name: name,
                    settingsConfig: config,
                    category: category,
                    apps: apps,
                    wireAPI: wireAPI,
                    extraModels: cleanedExtras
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
