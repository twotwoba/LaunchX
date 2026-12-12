import Carbon
import SwiftUI

// MARK: - AI 翻译设置视图

struct AITranslateSettingsView: View {
    @State private var settings = AITranslateSettings.load()
    @State private var showSelectionHotKeyPopover = false
    @State private var showInputHotKeyPopover = false
    @State private var showAddModelSheet = false
    @State private var showAddServiceSheet = false
    @State private var editingModel: AIModelConfig?
    @State private var editingService: TranslateServiceConfig?

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "AI 翻译",
                subtitle: "选词翻译与输入翻译"
            ) {
                ExtensionHeaderIcon(type: .aiTranslate)
            } trailing: {
                Toggle("", isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .onChange(of: settings.isEnabled) { _, _ in
                        settings.save()
                    }
            }

            SettingsPaneScroll {
                SettingsCard("快捷键") {
                    SettingsCardRow("选词翻译") {
                        TranslateHotKeyButton(
                            keyCode: $settings.selectionHotKeyCode,
                            modifiers: $settings.selectionHotKeyModifiers,
                            showPopover: $showSelectionHotKeyPopover,
                            hotKeyType: "translateSelection"
                        ) {
                            settings.save()
                            HotKeyService.shared.registerTranslateSelectionHotKey(
                                keyCode: settings.selectionHotKeyCode,
                                modifiers: settings.selectionHotKeyModifiers
                            )
                        }
                    }

                    SettingsCardDivider()

                    SettingsCardRow("输入翻译") {
                        TranslateHotKeyButton(
                            keyCode: $settings.inputHotKeyCode,
                            modifiers: $settings.inputHotKeyModifiers,
                            showPopover: $showInputHotKeyPopover,
                            hotKeyType: "translateInput"
                        ) {
                            settings.save()
                            HotKeyService.shared.registerTranslateInputHotKey(
                                keyCode: settings.inputHotKeyCode,
                                modifiers: settings.inputHotKeyModifiers
                            )
                        }
                    }
                }

                SettingsCard(
                    "AI 模型配置",
                    contentPadding: .settingsCardList,
                    accessory: {
                        Button {
                            showAddModelSheet = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("添加模型")
                    }
                ) {
                    if settings.modelConfigs.isEmpty {
                        SettingsEmptyState(
                            systemImage: "cpu",
                            title: "暂无模型配置",
                            message: "添加模型后即可用于翻译"
                        )
                    } else {
                        ForEach(Array(settings.modelConfigs.enumerated()), id: \.element.id) {
                            index, config in
                            if index > 0 {
                                SettingsCardDivider(
                                    leadingInset: SettingsMetrics.listRowHorizontal)
                            }

                            ModelConfigRow(
                                config: config,
                                isDefault: config.isDefault,
                                onEdit: { editingModel = config },
                                onDelete: { deleteModel(config) },
                                onSetDefault: { setDefaultModel(config) }
                            )
                        }
                    }
                }

                SettingsCard(
                    "翻译服务配置",
                    contentPadding: .settingsCardList,
                    accessory: {
                        Button {
                            showAddServiceSheet = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("添加翻译服务")
                    }
                ) {
                    if settings.serviceConfigs.isEmpty {
                        SettingsEmptyState(
                            systemImage: "character.bubble",
                            title: "暂无翻译服务",
                            message: "添加服务以配置翻译入口"
                        )
                    } else {
                        ForEach(Array(settings.serviceConfigs.enumerated()), id: \.element.id) {
                            index, config in
                            if index > 0 {
                                SettingsCardDivider(
                                    leadingInset: SettingsMetrics.listRowHorizontal)
                            }

                            ServiceConfigRow(
                                config: config,
                                onEdit: { editingService = config },
                                onToggle: { toggleService(config) }
                            )
                        }
                    }
                }

                SettingsFootnote("模型用于翻译请求，服务决定翻译入口使用的提示词与默认模型。")
            }
        }
        .sheet(isPresented: $showAddModelSheet) {
            ModelConfigEditorSheet(mode: .add) { newConfig in
                addModel(newConfig)
            }
        }
        .sheet(item: $editingModel) { config in
            ModelConfigEditorSheet(mode: .edit(config)) { updatedConfig in
                updateModel(updatedConfig)
            }
        }
        .sheet(isPresented: $showAddServiceSheet) {
            ServiceConfigEditorSheet(mode: .add) { newConfig in
                addService(newConfig)
            }
        }
        .sheet(item: $editingService) { config in
            ServiceConfigEditorSheet(mode: .edit(config)) { updatedConfig in
                updateService(updatedConfig)
            }
        }
    }

    // MARK: - 模型管理

    private func addModel(_ config: AIModelConfig) {
        var newConfig = config
        if settings.modelConfigs.isEmpty {
            newConfig = AIModelConfig(
                id: config.id,
                name: config.name,
                provider: config.provider,
                apiKey: config.apiKey,
                model: config.model,
                baseURL: config.baseURL,
                isDefault: true
            )
        }
        settings.modelConfigs.append(newConfig)
        settings.save()
    }

    private func updateModel(_ config: AIModelConfig) {
        if let index = settings.modelConfigs.firstIndex(where: { $0.id == config.id }) {
            settings.modelConfigs[index] = config
            settings.save()
        }
    }

    private func deleteModel(_ config: AIModelConfig) {
        settings.modelConfigs.removeAll { $0.id == config.id }
        // 如果删除的是默认模型，设置第一个为默认
        if config.isDefault && !settings.modelConfigs.isEmpty {
            settings.modelConfigs[0] = AIModelConfig(
                id: settings.modelConfigs[0].id,
                name: settings.modelConfigs[0].name,
                provider: settings.modelConfigs[0].provider,
                apiKey: settings.modelConfigs[0].apiKey,
                model: settings.modelConfigs[0].model,
                baseURL: settings.modelConfigs[0].baseURL,
                isDefault: true
            )
        }
        settings.save()
    }

    private func setDefaultModel(_ config: AIModelConfig) {
        for i in 0..<settings.modelConfigs.count {
            let isDefault = settings.modelConfigs[i].id == config.id
            settings.modelConfigs[i] = AIModelConfig(
                id: settings.modelConfigs[i].id,
                name: settings.modelConfigs[i].name,
                provider: settings.modelConfigs[i].provider,
                apiKey: settings.modelConfigs[i].apiKey,
                model: settings.modelConfigs[i].model,
                baseURL: settings.modelConfigs[i].baseURL,
                isDefault: isDefault
            )
        }
        settings.save()
    }

    // MARK: - 服务管理

    private func addService(_ config: TranslateServiceConfig) {
        settings.serviceConfigs.append(config)
        settings.save()
    }

    private func updateService(_ config: TranslateServiceConfig) {
        if let index = settings.serviceConfigs.firstIndex(where: { $0.id == config.id }) {
            settings.serviceConfigs[index] = config
            settings.save()
        }
    }

    private func toggleService(_ config: TranslateServiceConfig) {
        if let index = settings.serviceConfigs.firstIndex(where: { $0.id == config.id }) {
            settings.serviceConfigs[index] = TranslateServiceConfig(
                id: config.id,
                name: config.name,
                serviceType: config.serviceType,
                systemPrompt: config.systemPrompt,
                userPromptTemplate: config.userPromptTemplate,
                modelConfigId: config.modelConfigId,
                isEnabled: !config.isEnabled
            )
            settings.save()
        }
    }
}

