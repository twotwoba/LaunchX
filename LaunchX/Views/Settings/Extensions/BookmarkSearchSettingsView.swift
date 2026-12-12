import SwiftUI

struct BookmarkSearchSettingsView: View {
    @State private var settings = BookmarkSettings.load()
    @State private var bookmarkCount: Int = 0
    @State private var safariAccessible: Bool = true
    @State private var showHotKeyPopover: Bool = false
    @State private var selectedOption: BookmarkOpenWithOption = .special(.defaultBrowser)

    private var availableOpenWithOptions: [BookmarkOpenWithOption] {
        var options: [BookmarkOpenWithOption] = [
            .special(.bookmarkBrowser),
            .special(.defaultBrowser)
        ]

        for source in BookmarkSource.allCases where source.isInstalled {
            options.append(.browser(source))
        }

        return options
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "搜索书签",
                subtitle: "在搜索结果中直接打开浏览器书签"
            ) {
                ExtensionHeaderIcon(type: .bookmarkSearch)
            } trailing: {
                Toggle("", isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .onChange(of: settings.isEnabled) { _, _ in
                        settings.save()
                    }
            }

            SettingsPaneScroll {
                SettingsCard("通用") {
                    SettingsCardRow("直接打开扩展快捷键") {
                        ExtensionHotKeyButton(
                            keyCode: $settings.hotKeyCode,
                            modifiers: $settings.hotKeyModifiers,
                            showPopover: $showHotKeyPopover
                        )
                        .popover(isPresented: $showHotKeyPopover) {
                            ExtensionHotKeyRecorderPopover(
                                keyCode: $settings.hotKeyCode,
                                modifiers: $settings.hotKeyModifiers,
                                isPresented: $showHotKeyPopover,
                                exampleKey: "B",
                                onSave: { settings.save() },
                                onUnregister: { HotKeyService.shared.unregisterBookmarkHotKey() },
                                onRegister: { keyCode, modifiers in
                                    HotKeyService.shared.registerBookmarkHotKey(
                                        keyCode: keyCode, modifiers: modifiers)
                                },
                                checkConflict: { keyCode, modifiers in
                                    HotKeyService.shared.checkConflict(
                                        keyCode: keyCode,
                                        modifiers: modifiers,
                                        excludingMainHotKey: false
                                    )
                                }
                            )
                        }
                    }

                    SettingsCardDivider()

                    SettingsCardRow("别名") {
                        TextField("bk", text: $settings.alias)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 80)
                            .onChange(of: settings.alias) { _, _ in
                                settings.save()
                            }
                    }

                    SettingsCardDivider()

                    SettingsCardRow("打开浏览器") {
                        Picker("", selection: $selectedOption) {
                            ForEach(availableOpenWithOptions, id: \.id) { option in
                                HStack(spacing: 6) {
                                    Image(nsImage: ImageUtils.resizeIcon(option.icon, to: 16))
                                    Text(option.displayName)
                                }
                                .tag(option)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 150)
                        .onChange(of: selectedOption) { _, newValue in
                            settings.openWith = newValue.toBookmarkOpenWith()
                            settings.save()
                        }
                    }
                }

                SettingsCard(
                    "搜索浏览器",
                    accessory: {
                        HStack(spacing: 8) {
                            Text("已索引 \(bookmarkCount) 个")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("刷新") {
                                refreshBookmarks()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                ) {
                    let sources = BookmarkSource.allCases.filter { $0.isInstalled }
                    ForEach(Array(sources.enumerated()), id: \.element) { index, source in
                        if index > 0 {
                            SettingsCardDivider()
                        }

                        SettingsCardRow(
                            source.displayName,
                            subtitle: source == .safari && !safariAccessible
                                ? "需要完全磁盘访问权限才能读取" : nil
                        ) {
                            HStack(spacing: 8) {
                                Image(nsImage: source.icon)
                                    .resizable()
                                    .frame(width: 16, height: 16)

                                if source == .safari && !safariAccessible {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }

                                Toggle(
                                    "",
                                    isOn: Binding(
                                        get: { settings.enabledSources.contains(source) },
                                        set: { updateSourceEnabled(source, enabled: $0) }
                                    )
                                )
                                .toggleStyle(.checkbox)
                                .labelsHidden()
                                .disabled(source == .safari && !safariAccessible)
                            }
                        }
                    }
                }

                if !safariAccessible {
                    HStack(alignment: .top, spacing: 8) {
                        SettingsFootnote(
                            "需要完全磁盘访问权限才能读取 Safari 书签。", kind: .warning)
                        Button("打开设置") {
                            openFullDiskAccessSettings()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
        .onAppear {
            checkAccess()
            refreshBookmarks()
            selectedOption = BookmarkOpenWithOption.from(settings.openWith)
        }
    }

    private func updateSourceEnabled(_ source: BookmarkSource, enabled: Bool) {
        if enabled {
            if !settings.enabledSources.contains(source) {
                settings.enabledSources.append(source)
            }
        } else {
            settings.enabledSources.removeAll { $0 == source }
        }
        settings.save()
        refreshBookmarks()
    }

    private func checkAccess() {
        safariAccessible = BookmarkService.shared.checkFullDiskAccess()
    }

    private func refreshBookmarks() {
        BookmarkService.shared.clearCache()
        let bookmarks = BookmarkService.shared.getAllBookmarks(forceReload: true)
        bookmarkCount = bookmarks.count
    }

    private func openFullDiskAccessSettings() {
        if let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
        {
            AppOpener.open(url)
        }
    }
}
