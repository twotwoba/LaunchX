import SwiftUI

struct TwoFactorAuthSettingsView: View {
    @State private var settings = TwoFactorAuthSettings.load()
    @State private var showHotKeyPopover = false
    @State private var hasFullDiskAccess = false
    @State private var recentCodesCount = 0

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "2FA 短信",
                subtitle: "从短信中提取双重验证码"
            ) {
                ExtensionHeaderIcon(type: .twoFactorAuth)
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
                                exampleKey: "2",
                                onSave: { settings.save() },
                                onUnregister: { HotKeyService.shared.unregister2FAHotKey() },
                                onRegister: { keyCode, modifiers in
                                    HotKeyService.shared.register2FAHotKey(
                                        keyCode: keyCode, modifiers: modifiers)
                                },
                                checkConflict: { keyCode, modifiers in
                                    HotKeyService.shared.checkHotKeyConflict(
                                        keyCode: keyCode,
                                        modifiers: modifiers,
                                        excludeType: "2fa"
                                    )
                                }
                            )
                        }
                    }

                    SettingsCardDivider()

                    SettingsCardRow("别名") {
                        TextField("2fa", text: $settings.alias)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 80)
                            .onChange(of: settings.alias) { _, _ in
                                settings.save()
                            }
                    }

                    SettingsCardDivider()

                    SettingsCardRow("搜索时间范围") {
                        Picker("", selection: $settings.timeSpanMinutes) {
                            Text("最近 5 分钟").tag(5)
                            Text("最近 10 分钟").tag(10)
                            Text("最近 30 分钟").tag(30)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 150)
                        .onChange(of: settings.timeSpanMinutes) { _, _ in
                            settings.save()
                            refreshCodesCount()
                        }
                    }

                    SettingsCardDivider()

                    SettingsCardRow(
                        "复制后删除短信",
                        subtitle:
                            "因苹果限制无法静默删除：复制后屏幕会出现约 2 秒的自动操作，且会删除该发送者的整个对话"
                    ) {
                        Toggle("", isOn: $settings.deleteAfterCopy)
                            .toggleStyle(.checkbox)
                            .labelsHidden()
                            .onChange(of: settings.deleteAfterCopy) { _, _ in
                                settings.save()
                            }
                    }
                }

                SettingsCard(
                    "权限状态",
                    accessory: {
                        if !hasFullDiskAccess {
                            Button("授权") {
                                openFullDiskAccessSettings()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                ) {
                    SettingsCardRow("完全磁盘访问") {
                        HStack(spacing: 6) {
                            Image(
                                systemName: hasFullDiskAccess
                                    ? "checkmark.circle.fill" : "xmark.circle.fill"
                            )
                            .font(.system(size: 12))
                            .foregroundStyle(hasFullDiskAccess ? Color.green : Color.red)

                            Text(hasFullDiskAccess ? "已开启" : "未开启")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if hasFullDiskAccess {
                        SettingsCardDivider()

                        SettingsCardRow(
                            "已找到验证码",
                            subtitle: "最近 \(settings.timeSpanMinutes) 分钟内的短信"
                        ) {
                            HStack(spacing: 8) {
                                Text("\(recentCodesCount) 个")
                                    .font(.callout.weight(.medium))
                                    .monospacedDigit()

                                Button("刷新") {
                                    refreshCodesCount()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                }

                SettingsCard(
                    "iPhone 短信转发设置",
                    contentPadding: .settingsCardList,
                    accessory: {
                        Button("打开「信息」应用") {
                            if let url = URL(string: "messages://") {
                                AppOpener.open(url)
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                ) {
                    let steps = [
                        "确保 iPhone 和 Mac 登录同一 Apple ID",
                        "iPhone：设置 → 信息 → 短信转发",
                        "开启此 Mac 的短信转发开关",
                        "Mac：打开「信息」应用并登录",
                    ]
                    ForEach(Array(steps.enumerated()), id: \.element) { index, step in
                        if index > 0 {
                            SettingsCardDivider(
                                leadingInset: SettingsMetrics.listRowHorizontal)
                        }

                        SettingsListRow(
                            title: step,
                            leading: {
                                Text("\(index + 1)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 18, height: 18)
                                    .background(
                                        Circle().fill(
                                            Color(nsColor: LaunchXTheme.Color.controlSurface))
                                    )
                            }
                        )
                    }
                }
            }
        }
        .onAppear {
            checkPermissions()
            refreshCodesCount()
        }
    }

    private func checkPermissions() {
        hasFullDiskAccess = TwoFactorAuthService.shared.checkFullDiskAccess()
    }

    private func refreshCodesCount() {
        guard hasFullDiskAccess else {
            recentCodesCount = 0
            return
        }
        let codes = TwoFactorAuthService.shared.getRecentCodes(
            timeSpanMinutes: settings.timeSpanMinutes)
        recentCodesCount = codes.count
    }

    private func openFullDiskAccessSettings() {
        if let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
        {
            AppOpener.open(url)
        }
    }
}
