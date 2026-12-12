import SwiftUI

struct RemindersSettingsView: View {
    @State private var settings = RemindersSettings.load()
    @State private var isAuthorized = false

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "提醒事项",
                subtitle: "在搜索面板中显示今天和逾期的任务"
            ) {
                ExtensionHeaderIcon(type: .reminders)
            } trailing: {
                Toggle("", isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .onChange(of: settings.isEnabled) { _, newValue in
                        settings.save()
                        if newValue && !isAuthorized {
                            requestAuthorization()
                        } else if !newValue {
                            // 关闭时清空搜索面板中的提醒事项
                            clearRemindersInSearchPanel()
                        }
                    }
            }

            SettingsPaneScroll {
                SettingsCard("权限") {
                    SettingsCardRow(
                        "提醒事项访问",
                        subtitle: "用于读取今天和逾期的提醒事项；关闭后将不再出现在搜索结果中"
                    ) {
                        HStack(spacing: 8) {
                            HStack(spacing: 4) {
                                Image(
                                    systemName: isAuthorized
                                        ? "checkmark.circle.fill"
                                        : "exclamationmark.triangle.fill"
                                )
                                Text(isAuthorized ? "已授权" : "未授权")
                            }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isAuthorized ? Color.green : Color.orange)

                            if !isAuthorized {
                                Button("授权") {
                                    requestAuthorization()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            checkAuthorizationStatus()
        }
    }

    private func checkAuthorizationStatus() {
        isAuthorized = RemindersService.shared.checkAuthorization()
    }

    private func requestAuthorization() {
        RemindersService.shared.requestAccess { granted in
            isAuthorized = granted
        }
    }

    private func clearRemindersInSearchPanel() {
        NotificationCenter.default.post(
            name: Notification.Name("ClearRemindersNotification"), object: nil)
    }
}

#Preview {
    RemindersSettingsView()
        .frame(width: 600, height: 400)
}
