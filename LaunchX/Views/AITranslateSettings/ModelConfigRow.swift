import Carbon
import SwiftUI

// MARK: - 模型配置行

struct ModelConfigRow: View {
    let config: AIModelConfig
    let isDefault: Bool
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onSetDefault: () -> Void

    var body: some View {
        SettingsListRow(
            title: config.name,
            subtitle: "\(config.model) · \(config.provider.displayName)",
            isEmphasized: isDefault,
            leading: {
                Image(systemName: isDefault ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(isDefault ? Color.green : Color.secondary.opacity(0.4))
                    .frame(width: 20)
            },
            trailing: { _ in
                HStack(spacing: 8) {
                    if !isDefault {
                        Button("设为默认", action: onSetDefault)
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                    }

                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("编辑")

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.red.opacity(0.7))
                    .help("删除")
                }
            }
        )
    }
}
