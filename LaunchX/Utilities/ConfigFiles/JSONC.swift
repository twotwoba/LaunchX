import Foundation

/// 极简 JSONC 处理：去除注释与尾随逗号，输出标准 JSON
enum JSONC {
    static func parseObject(_ text: String) -> [String: Any]? {
        let cleaned = stripTrailingCommas(stripComments(text))
        guard let data = cleaned.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    static func stripComments(_ input: String) -> String {
        var result = ""
        result.reserveCapacity(input.count)

        var inString = false
        var escaped = false
        var inLineComment = false
        var inBlockComment = false
        var index = input.startIndex

        while index < input.endIndex {
            let char = input[index]
            let nextIndex = input.index(after: index)
            let next: Character? = nextIndex < input.endIndex ? input[nextIndex] : nil

            if inLineComment {
                if char == "\n" {
                    inLineComment = false
                    result.append(char)
                } else {
                    result.append(" ")
                }
                index = nextIndex
                continue
            }

            if inBlockComment {
                if char == "*", next == "/" {
                    inBlockComment = false
                    result.append("  ")
                    index = input.index(after: nextIndex)
                } else {
                    result.append(char == "\n" ? "\n" : " ")
                    index = nextIndex
                }
                continue
            }

            if inString {
                result.append(char)
                if escaped {
                    escaped = false
                } else if char == "\\" {
                    escaped = true
                } else if char == "\"" {
                    inString = false
                }
                index = nextIndex
                continue
            }

            if char == "\"" {
                inString = true
                result.append(char)
                index = nextIndex
                continue
            }

            if char == "/", next == "/" {
                inLineComment = true
                result.append("  ")
                index = input.index(after: nextIndex)
                continue
            }

            if char == "/", next == "*" {
                inBlockComment = true
                result.append("  ")
                index = input.index(after: nextIndex)
                continue
            }

            result.append(char)
            index = nextIndex
        }

        return result
    }

    static func stripTrailingCommas(_ input: String) -> String {
        var chars = Array(input)
        var inString = false
        var escaped = false
        var i = 0

        while i < chars.count {
            let c = chars[i]
            if inString {
                if escaped {
                    escaped = false
                } else if c == "\\" {
                    escaped = true
                } else if c == "\"" {
                    inString = false
                }
                i += 1
                continue
            }
            if c == "\"" {
                inString = true
                i += 1
                continue
            }
            if c == "," {
                var j = i + 1
                while j < chars.count, chars[j].isWhitespace {
                    j += 1
                }
                if j < chars.count, chars[j] == "}" || chars[j] == "]" {
                    chars[i] = " "
                }
            }
            i += 1
        }

        return String(chars)
    }
}
