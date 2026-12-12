import Carbon
import SwiftUI

// MARK: - 服务配置行

struct ServiceConfigRow: View {
    let config: TranslateServiceConfig
    let onEdit: () -> Void
    let onToggle: () -> Void

    var body: some View {
        SettingsListRow(
            title: config.name,
            subtitle: config.serviceType.displayName,
            isDimmed: !config.isEnabled,
            leading: {
                Image(systemName: config.serviceType.iconName)
                    .font(.system(size: 14))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 20)
            },
            trailing: { isHovered in
                HStack(spacing: 8) {
                    if isHovered {
                        Button(action: onEdit) {
                            Image(systemName: "pencil")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help("编辑")
                    }

                    Toggle(
                        "",
                        isOn: Binding(
                            get: { config.isEnabled },
                            set: { _ in onToggle() }
                        )
                    )
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                }
            }
        )
    }
}
