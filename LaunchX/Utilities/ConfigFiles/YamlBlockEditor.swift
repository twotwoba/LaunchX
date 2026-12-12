import Foundation

/// 面向 YAML 配置的定向块编辑器。
/// 只改指定顶层块的缩进行，保留文件其他内容与注释。
struct YamlBlockEditor {
    private(set) var lines: [String]

    init(text: String) {
        lines = text.components(separatedBy: "\n")
    }

    func serialize() -> String {
        lines.joined(separator: "\n")
    }

    // MARK: - 顶层 mapping

    mutating func setTopLevelMappingKeys(block: String, values: [(String, String)]) {
        guard !values.isEmpty else { return }
        ensureBlock(block)

        guard let range = blockRange(block) else { return }
        var blockLines = Array(lines[range.header..<range.end])

        // `model: ""` 这类标量哨兵 → 改成 mapping
        if let top = topLevelKey(blockLines[0]), !top.value.isEmpty, !top.value.hasPrefix("#") {
            blockLines[0] = "\(block):"
        }

        for (key, value) in values {
            if let idx = keyIndex(in: blockLines, key: key) {
                blockLines[idx] = replacingValue(in: blockLines[idx], key: key, value: value)
            } else {
                let insertAt = insertionIndex(in: blockLines)
                blockLines.insert("  \(key): \(value)", at: insertAt)
            }
        }

        lines.replaceSubrange(range.header..<range.end, with: blockLines)
    }

    mutating func removeTopLevelMappingKeys(block: String, keys: [String]) {
        guard let range = blockRange(block) else { return }
        var blockLines = Array(lines[range.header..<range.end])
        blockLines.removeAll { line in
            guard indent(of: line) == 2, !isBlankOrComment(line) else { return false }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return keys.contains { trimmed.hasPrefix("\($0):") }
        }
        lines.replaceSubrange(range.header..<range.end, with: blockLines)
    }

    func topLevelMappingValue(block: String, key: String) -> String? {
        guard let range = blockRange(block) else { return nil }
        let blockLines = Array(lines[range.header..<range.end])
        guard let idx = keyIndex(in: blockLines, key: key) else { return nil }
        let trimmed = blockLines[idx].trimmingCharacters(in: .whitespaces)
        guard let colon = trimmed.firstIndex(of: ":") else { return nil }
        var value = String(trimmed[trimmed.index(after: colon)...])
            .trimmingCharacters(in: .whitespaces)
        if let hash = trailingCommentIndex(value) {
            value = String(value[..<hash]).trimmingCharacters(in: .whitespaces)
        }
        return unquote(value)
    }

    // MARK: - 嵌套条目（mcp_servers 等）

    /// 用预渲染的行替换某个二级条目。
    /// - Parameter renderedEntry: 必须已带缩进，如 `["  github:", "    command: \"npx\""]`
    mutating func setNestedEntry(block: String, entry: String, renderedEntry: [String]) {
        ensureBlock(block)
        guard let range = blockRange(block) else { return }
        var blockLines = Array(lines[range.header..<range.end])

        removeNestedEntryLines(&blockLines, entry: entry)
        let insertAt = insertionIndex(in: blockLines)
        blockLines.insert(contentsOf: renderedEntry, at: insertAt)

        lines.replaceSubrange(range.header..<range.end, with: blockLines)
    }

    mutating func removeNestedEntry(block: String, entry: String) {
        guard let range = blockRange(block) else { return }
        var blockLines = Array(lines[range.header..<range.end])
        removeNestedEntryLines(&blockLines, entry: entry)
        lines.replaceSubrange(range.header..<range.end, with: blockLines)
    }

    func nestedEntries(block: String) -> [String] {
        guard let range = blockRange(block) else { return [] }
        let blockLines = Array(lines[range.header..<range.end])
        return blockLines.compactMap { line in
            guard indent(of: line) == 2, !isBlankOrComment(line) else { return nil }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let colon = trimmed.firstIndex(of: ":") else { return nil }
            let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
            return key.isEmpty ? nil : unquote(key)
        }
    }

    func nestedEntryValues(block: String, entry: String) -> [String: String] {
        guard let range = blockRange(block) else { return [:] }
        let blockLines = Array(lines[range.header..<range.end])
        guard let idx = entryIndex(in: blockLines, entry: entry) else { return [:] }

        var result: [String: String] = [:]
        var i = idx + 1
        while i < blockLines.count {
            let line = blockLines[i]
            if isBlankOrComment(line) {
                i += 1
                continue
            }
            if indent(of: line) <= 2 { break }

            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let colon = trimmed.firstIndex(of: ":") {
                let key = unquote(String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces))
                var value = String(trimmed[trimmed.index(after: colon)...])
                    .trimmingCharacters(in: .whitespaces)
                if let hash = trailingCommentIndex(value) {
                    value = String(value[..<hash]).trimmingCharacters(in: .whitespaces)
                }
                result[key] = unquote(value)
            }
            i += 1
        }
        return result
    }

    /// 读取二级条目下的三级 key（例如 providers.<name>.models.<model>）
    func nestedSubKeys(block: String, entry: String, subBlock: String) -> [String] {
        guard let range = blockRange(block) else { return [] }
        let blockLines = Array(lines[range.header..<range.end])
        guard let idx = entryIndex(in: blockLines, entry: entry) else { return [] }

        var subIndex: Int?
        var i = idx + 1
        while i < blockLines.count {
            let line = blockLines[i]
            if isBlankOrComment(line) {
                i += 1
                continue
            }
            if indent(of: line) <= 2 { break }
            if indent(of: line) == 4, line.trimmingCharacters(in: .whitespaces).hasPrefix("\(subBlock):") {
                subIndex = i
                break
            }
            i += 1
        }
        guard let start = subIndex else { return [] }

        var keys: [String] = []
        var j = start + 1
        while j < blockLines.count {
            let line = blockLines[j]
            if isBlankOrComment(line) {
                j += 1
                continue
            }
            if indent(of: line) <= 4 { break }
            if indent(of: line) == 6 {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if let colon = trimmed.firstIndex(of: ":") {
                    let key = unquote(String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces))
                    if !key.isEmpty { keys.append(key) }
                }
            }
            j += 1
        }
        return keys
    }

    // MARK: - 内部

    private func removeNestedEntryLines(_ blockLines: inout [String], entry: String) {
        guard let idx = entryIndex(in: blockLines, entry: entry) else { return }
        var end = idx + 1
        while end < blockLines.count {
            let line = blockLines[end]
            if isBlankOrComment(line) {
                end += 1
                continue
            }
            if indent(of: line) <= 2 { break }
            end += 1
        }
        blockLines.removeSubrange(idx..<end)
    }

    private mutating func ensureBlock(_ block: String) {
        if blockRange(block) != nil { return }
        if lines.last?.isEmpty == false {
            lines.append("")
        }
        lines.append("\(block):")
    }

    private func blockRange(_ name: String) -> (header: Int, end: Int)? {
        guard let header = lines.firstIndex(where: { topLevelKey($0)?.key == name }) else {
            return nil
        }
        var end = lines.count
        for i in (header + 1)..<lines.count {
            if topLevelKey(lines[i]) != nil {
                end = i
                break
            }
        }
        return (header, end)
    }

    private func topLevelKey(_ line: String) -> (key: String, value: String)? {
        guard !line.isEmpty,
              line.first != " ",
              line.first != "\t",
              line.first != "#",
              let colon = line.firstIndex(of: ":") else {
            return nil
        }
        let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, !key.contains("#") else { return nil }
        let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        return (key, value)
    }

    private func keyIndex(in blockLines: [String], key: String) -> Int? {
        for i in blockLines.indices.dropFirst() {
            let line = blockLines[i]
            guard indent(of: line) == 2, !isBlankOrComment(line) else { continue }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("\(key):") {
                return i
            }
        }
        return nil
    }

    private func entryIndex(in blockLines: [String], entry: String) -> Int? {
        for i in blockLines.indices.dropFirst() {
            let line = blockLines[i]
            guard indent(of: line) == 2, !isBlankOrComment(line) else { continue }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let colon = trimmed.firstIndex(of: ":") else { continue }
            let key = unquote(String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces))
            if key == entry { return i }
        }
        return nil
    }

    private func insertionIndex(in blockLines: [String]) -> Int {
        var lastContent = 0
        for i in blockLines.indices.dropFirst() where !isBlankOrComment(blockLines[i]) {
            lastContent = i
        }
        return lastContent + 1
    }

    private func replacingValue(in line: String, key: String, value: String) -> String {
        let comment = trailingComment(line)
        var result = "  \(key): \(value)"
        if let comment {
            result += " \(comment)"
        }
        return result
    }

    private func trailingComment(_ line: String) -> String? {
        guard let idx = trailingCommentIndex(line) else { return nil }
        return String(line[idx...]).trimmingCharacters(in: .whitespaces)
    }

    private func trailingCommentIndex(_ line: String) -> String.Index? {
        var inSingle = false
        var inDouble = false
        var escaped = false
        var index = line.startIndex

        while index < line.endIndex {
            let char = line[index]
            if inDouble {
                if escaped { escaped = false }
                else if char == "\\" { escaped = true }
                else if char == "\"" { inDouble = false }
            } else if inSingle {
                if char == "'" { inSingle = false }
            } else {
                if char == "\"" { inDouble = true }
                else if char == "'" { inSingle = true }
                else if char == "#" { return index }
            }
            index = line.index(after: index)
        }
        return nil
    }

    private func indent(of line: String) -> Int {
        line.prefix { $0 == " " }.count
    }

    private func isBlankOrComment(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty || trimmed.hasPrefix("#")
    }

    private func unquote(_ value: String) -> String {
        var result = value
        if result.count >= 2, result.hasPrefix("\""), result.hasSuffix("\"") {
            result = String(result.dropFirst().dropLast())
            result = result
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
        } else if result.count >= 2, result.hasPrefix("'"), result.hasSuffix("'") {
            result = String(result.dropFirst().dropLast())
                .replacingOccurrences(of: "''", with: "'")
        }
        return result
    }
}

/// YAML 值渲染
enum YamlValue {
    static func scalar(_ value: String) -> String {
        "\"\(escape(value))\""
    }

    static func inlineList(_ values: [String]) -> String {
        "[" + values.map(scalar).joined(separator: ", ") + "]"
    }

    static func inlineMap(_ values: [String: String]) -> String {
        let items = values.keys.sorted().map { "\(scalar($0)): \(scalar(values[$0]!))" }
        return "{ " + items.joined(separator: ", ") + " }"
    }

    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
    }
}
