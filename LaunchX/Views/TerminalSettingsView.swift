import SwiftUI

struct TerminalSettingsView: View {
    @State private var settings = TerminalSettings.load()

    // 过滤出系统中已安装的终端，或者始终保留系统自带终端作为兜底
    private var availableTerminals: [TerminalType] {
        TerminalType.allCases.filter { $0.isInstalled || $0 == .appleTerminal }
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "终端",
                subtitle: "选择默认使用的终端应用"
            ) {
                ExtensionHeaderIcon(type: .terminal)
            }

            SettingsPaneScroll {
                SettingsCard("终端") {
                    SettingsCardRow(
                        "默认终端工具",
                        subtitle: "选择「cd 至此」功能默认使用的终端应用，仅显示当前系统中已安装的终端"
                    ) {
                        Picker("", selection: $settings.selectedTerminal) {
                            ForEach(availableTerminals) { type in
                                Text(type.displayName).tag(type)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 150, alignment: .leading)
                        .onChange(of: settings.selectedTerminal) { _, _ in
                            settings.save()
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    TerminalSettingsView()
        .frame(width: 600, height: 400)
}
