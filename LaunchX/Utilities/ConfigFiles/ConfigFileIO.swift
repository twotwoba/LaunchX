import Foundation

/// CLI 原生配置文件的读写工具：备份 + 原子写入 + 权限控制
enum ConfigFileIO {
    private static let fm = FileManager.default

    // MARK: - 读取

    static func readText(_ url: URL) -> String? {
        guard fm.fileExists(atPath: url.path) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    static func readJSONObject(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    static func readJSON(_ url: URL) -> Any? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    // MARK: - 写入

    static func writeJSONObject(_ object: [String: Any], to url: URL) throws {
        try writeJSON(object, to: url)
    }

    static func writeJSON(_ object: Any, to url: URL) throws {
        let data = try JSONSerialization.data(
            withJSONObject: object,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        try atomicWrite(data, to: url)
    }

    static func writeText(_ text: String, to url: URL) throws {
        guard let data = text.data(using: .utf8) else { return }
        try atomicWrite(data, to: url)
    }

    static func atomicWrite(_ data: Data, to url: URL) throws {
        try ensureParentDirectory(for: url)
        backupIfExists(url)

        let temp = url.deletingLastPathComponent()
            .appendingPathComponent(".tmp_launchx_\(UUID().uuidString)")

        do {
            try data.write(to: temp, options: [])
            if fm.fileExists(atPath: url.path) {
                if (try? fm.replaceItemAt(url, withItemAt: temp)) == nil {
                    try? fm.removeItem(at: url)
                    try fm.moveItem(at: temp, to: url)
                }
            } else {
                try fm.moveItem(at: temp, to: url)
            }
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
    }

    static func ensureParentDirectory(for url: URL) throws {
        let dir = url.deletingLastPathComponent()
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    static func setPermissions(_ url: URL, mode: Int) {
        try? fm.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
    }

    // MARK: - 备份

    @discardableResult
    static func backupIfExists(_ url: URL, keep: Int = 10) -> URL? {
        guard fm.fileExists(atPath: url.path) else { return nil }

        let backupDir = backupRoot
        try? fm.createDirectory(at: backupDir, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let stamp = formatter.string(from: Date())
        let name = url.path
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let target = backupDir.appendingPathComponent("\(name)_\(stamp).bak")

        try? fm.removeItem(at: target)
        guard (try? fm.copyItem(at: url, to: target)) != nil else { return nil }
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
        cleanupBackups(in: backupDir, prefix: name, keep: keep)
        return target
    }

    private static var backupRoot: URL {
        fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("LaunchX/backups/configs", isDirectory: true)
    }

    private static func cleanupBackups(in dir: URL, prefix: String, keep: Int) {
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return
        }
        let matches = files
            .filter { $0.lastPathComponent.hasPrefix("\(prefix)_") && $0.pathExtension == "bak" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for file in matches.dropFirst(keep) {
            try? fm.removeItem(at: file)
        }
    }
}
