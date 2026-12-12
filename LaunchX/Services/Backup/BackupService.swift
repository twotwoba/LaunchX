import AppKit
import Foundation
import UniformTypeIdentifiers

/// 备份服务 - 处理应用全部配置的导出和导入
final class BackupService {
    static let shared = BackupService()

    /// 导入前的自动快照保留份数
    private static let autoSnapshotKeepCount = 10

    private init() {}

    /// 自动快照目录：~/Library/Application Support/LaunchX/backups
    private var autoSnapshotDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("LaunchX/backups", isDirectory: true)
    }

    /// 导出全部配置到文件
    func exportConfiguration() {
        let backup = BackupModel.createCurrent()

        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.json]
        savePanel.canCreateDirectories = true
        savePanel.nameFieldStringValue = "LaunchX_Backup_\(formatDate(Date())).json"
        savePanel.title = "导出 LaunchX 配置"
        savePanel.message = "将保存全部设置、快捷键与数据（含 API Key）"

        savePanel.begin { result in
            if result == .OK, let url = savePanel.url {
                do {
                    let data = try BackupModel.makeEncoder().encode(backup)
                    try data.write(to: url)

                    self.showAlert(
                        title: "导出成功", message: "配置已成功备份至：\n\(url.lastPathComponent)")
                } catch {
                    self.showAlert(
                        title: "导出失败", message: "发生错误：\(error.localizedDescription)",
                        style: .critical)
                }
            }
        }
    }

    /// 从文件导入全部配置
    func importConfiguration() {
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.json]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.canChooseFiles = true
        openPanel.title = "导入 LaunchX 配置"
        openPanel.message = "请选择要导入的 LaunchX 备份文件 (.json)"

        openPanel.begin { result in
            if result == .OK, let url = openPanel.url {
                do {
                    let data = try Data(contentsOf: url)
                    let backup = try BackupModel.makeDecoder().decode(BackupModel.self, from: data)

                    // 确认弹窗
                    let alert = NSAlert()
                    alert.messageText = "确认导入 LaunchX 配置？"
                    alert.informativeText =
                        "导入将覆盖通用、搜索、工具管理、高级扩展、AI 管理与性能的全部设置和数据。"
                        + "导入前会自动备份当前配置到本机，必要时可找回。"
                    alert.addButton(withTitle: "确认导入")
                    alert.addButton(withTitle: "取消")

                    if alert.runModal() == .alertFirstButtonReturn {
                        let snapshotName = try? self.writeAutoSnapshot()
                        try backup.apply()

                        // 额外处理：让 SnippetService 重新从磁盘加载内存数据
                        SnippetService.shared.reloadAfterImport()

                        let snapshotHint = snapshotName.map { "\n当前配置已备份为 \($0)。" } ?? ""
                        self.showAlert(
                            title: "导入成功",
                            message: "配置已恢复，建议重启 LaunchX 以确保所有功能完全生效。"
                                + snapshotHint)
                    }
                } catch {
                    self.showAlert(
                        title: "导入失败", message: "无效的备份文件或读取错误：\(error.localizedDescription)",
                        style: .critical)
                }
            }
        }
    }

    // MARK: - 私有辅助方法

    /// 导入前把当前配置写成快照，返回文件名；写入失败时不阻断导入
    private func writeAutoSnapshot() throws -> String {
        let backup = BackupModel.createCurrent()
        try FileManager.default.createDirectory(
            at: autoSnapshotDirectory, withIntermediateDirectories: true)

        let name = "LaunchX_AutoBackup_\(formatDate(Date())).json"
        let url = autoSnapshotDirectory.appendingPathComponent(name)

        let data = try BackupModel.makeEncoder().encode(backup)
        try data.write(to: url)

        cleanupAutoSnapshots()
        return name
    }

    private func cleanupAutoSnapshots() {
        guard
            let files = try? FileManager.default.contentsOfDirectory(
                at: autoSnapshotDirectory, includingPropertiesForKeys: nil
            )
            .filter({ $0.lastPathComponent.hasPrefix("LaunchX_AutoBackup_") })
            .sorted(by: { $0.lastPathComponent > $1.lastPathComponent })
        else { return }

        for file in files.dropFirst(Self.autoSnapshotKeepCount) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.string(from: date)
    }

    private func showAlert(title: String, message: String, style: NSAlert.Style = .informational) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = message
            alert.alertStyle = style
            alert.addButton(withTitle: "好的")
            alert.runModal()
        }
    }
}
