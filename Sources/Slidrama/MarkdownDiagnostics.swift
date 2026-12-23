import Foundation
import Yams

/// Lightweight, offline markdown checks shown in the editor status bar.
/// These catch the mistakes that are most likely to break a live talk.
struct MarkdownDiagnostic: Equatable {
    enum Severity { case warning, error }
    let line: Int
    let message: String
    let severity: Severity
}

enum MarkdownDiagnostics {
    private static let imagePattern = try? NSRegularExpression(pattern: "!\\[[^\\]]*\\]\\(([^)\\s]+)")
    private static let marpThemes: Set<String> = ["default", "gaia", "uncover"]

    static func check(text: String, baseURL: URL?) -> [MarkdownDiagnostic] {
        let lines = text.components(separatedBy: "\n")
        var out: [MarkdownDiagnostic] = []
        out += frontmatterIssues(lines)
        let (fenceIssues, fencedLines) = fenceIssues(lines)
        out += fenceIssues
        out += mathIssues(lines, fencedLines: fencedLines)
        if let base = baseURL {
            out += imageIssues(lines, fencedLines: fencedLines, base: base)
        }
        out += directiveCommentIssues(lines)
        return out
    }

    /// 1. frontmatter fence balance + basic "key: value" shape.
    private static func frontmatterIssues(_ lines: [String]) -> [MarkdownDiagnostic] {
        guard let first = lines.first, first.trimmingCharacters(in: .whitespaces) == "---" else { return [] }
        var close: Int?
        for i in 1..<max(1, lines.count) {
            if lines[i].trimmingCharacters(in: .whitespaces) == "---" { close = i; break }
        }
        guard let c = close else {
            // No closing fence: report and keep it simple.
            return [MarkdownDiagnostic(line: 1, message: L10n.t("frontmatter 缺少结束的 ---", "Frontmatter is missing its closing ---"), severity: .error)]
        }
        var out: [MarkdownDiagnostic] = []
        var seenKeys: [String: Int] = [:]
        let themeIDs = Set(DeckTemplates.themes().map(\.id))
        for i in 1..<c where !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
            out += frontmatterLineIssue(lines[i], lineNumber: i + 1, seenKeys: &seenKeys, themeIDs: themeIDs)
        }
        return out
    }

    private static func frontmatterLineIssue(_ l: String, lineNumber: Int, seenKeys: inout [String: Int], themeIDs: Set<String>) -> [MarkdownDiagnostic] {
        if !l.contains(":") && !l.hasPrefix(" ") && !l.hasPrefix("\t") && !l.hasPrefix("-") {
            return [MarkdownDiagnostic(line: lineNumber,
                                       message: L10n.t("frontmatter 行缺少 key: value：\(l)", "Frontmatter line is missing key: value: \(l)"),
                                       severity: .warning)]
        }
        var out: [MarkdownDiagnostic] = []
        let parts = l.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let key = parts.first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        let value = parts.dropFirst().first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        if !key.isEmpty, !key.hasPrefix(" ") {
            if let firstLine = seenKeys[key] {
                out.append(MarkdownDiagnostic(line: lineNumber,
                                              message: L10n.t("重复的全局指令：\(key)（首次在第 \(firstLine) 行）", "Duplicate global directive: \(key) (first on line \(firstLine))"),
                                              severity: .warning))
            } else {
                seenKeys[key] = lineNumber
            }
        }
        if key == "theme", !value.isEmpty {
            let v = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if !themeIDs.contains(v) && !marpThemes.contains(v.lowercased()) {
                out.append(MarkdownDiagnostic(line: lineNumber,
                                              message: L10n.t("未知主题：\(v)", "Unknown theme: \(v)"),
                                              severity: .warning))
            }
        }
        if key == "headingDivider", !value.isEmpty, MarpCompat.parseHeadingDivider(value).isEmpty {
            out.append(MarkdownDiagnostic(line: lineNumber,
                                          message: L10n.t("headingDivider 需为 1–6 或级别数组", "headingDivider must be 1–6 or an array of levels"),
                                          severity: .warning))
        }
        return out
    }

    /// 2. code fences (odd count = unclosed) and collect fence line ranges.
    private static func fenceIssues(_ lines: [String]) -> ([MarkdownDiagnostic], Set<Int>) {
        var inFence = false
        var fenceStart = 0
        var fencedLines = Set<Int>()
        for (i, l) in lines.enumerated() {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") || t.hasPrefix("~~~") {
                if inFence { inFence = false } else { inFence = true; fenceStart = i + 1 }
                fencedLines.insert(i)
            } else if inFence {
                fencedLines.insert(i)
            }
        }
        if inFence {
            return ([MarkdownDiagnostic(line: fenceStart, message: L10n.t("代码围栏没有关闭", "Unclosed code fence"), severity: .error)], fencedLines)
        }
        return ([], fencedLines)
    }

    /// 3. math dollars outside code fences: odd count.
    private static func mathIssues(_ lines: [String], fencedLines: Set<Int>) -> [MarkdownDiagnostic] {
        var dollars = 0
        for (i, l) in lines.enumerated() where !fencedLines.contains(i) {
            let ns = l as NSString
            var escaped = false
            for j in 0..<ns.length {
                let ch = ns.character(at: j)
                if ch == 92 { escaped.toggle(); continue } // backslash
                if ch == 36 && !escaped { dollars += 1 }   // $
                escaped = false
            }
        }
        if dollars % 2 != 0 {
            return [MarkdownDiagnostic(line: lines.count, message: L10n.t("公式 $ 符号数量不成对", "Unbalanced $ math delimiters"), severity: .warning)]
        }
        return []
    }

    /// 4. local image paths that do not exist.
    private static func imageIssues(_ lines: [String], fencedLines: Set<Int>, base: URL) -> [MarkdownDiagnostic] {
        guard let pattern = imagePattern else { return [] }
        var out: [MarkdownDiagnostic] = []
        for (i, l) in lines.enumerated() where !fencedLines.contains(i) {
            let ns = l as NSString
            let matches = pattern.matches(in: l, range: NSRange(location: 0, length: ns.length))
            for m in matches where m.numberOfRanges > 1 {
                let raw = ns.substring(with: m.range(at: 1))
                let path = raw.removingPercentEncoding ?? raw
                if path.hasPrefix("http://") || path.hasPrefix("https://") || path.hasPrefix("data:") || path.hasPrefix("#") { continue }
                let candidate = URL(fileURLWithPath: path, relativeTo: base).standardizedFileURL
                if !FileManager.default.fileExists(atPath: candidate.path) {
                    out.append(MarkdownDiagnostic(line: i + 1,
                                                  message: L10n.t("图片不存在：\(path)", "Image not found: \(path)"),
                                                  severity: .warning))
                }
            }
        }
        return out
    }

    /// 5. Marp-style directive comments: unknown _keys / invalid transitions.
    private static func directiveCommentIssues(_ lines: [String]) -> [MarkdownDiagnostic] {
        var out: [MarkdownDiagnostic] = []
        var li = 0
        while li < lines.count {
            let t = lines[li].trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("<!--") else { li += 1; continue }
            let startLine = li
            var block: [String] = []
            var end = li
            while end < lines.count {
                block.append(lines[end])
                if lines[end].contains("-->") { break }
                end += 1
            }
            var joined = block.joined(separator: "\n")
            if let open = joined.range(of: "<!--") { joined = String(joined[open.upperBound...]) }
            if let close = joined.range(of: "-->") { joined = String(joined[..<close.lowerBound]) }
            let trimmed = joined.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, !trimmed.hasPrefix(".slide:"),
               let obj = try? Yams.load(yaml: trimmed) as? [String: Any] {
                out += directiveCommentIssues(obj, line: startLine + 1)
            }
            li = max(li + 1, end + 1)
        }
        return out
    }

    private static func directiveCommentIssues(_ obj: [String: Any], line: Int) -> [MarkdownDiagnostic] {
        var out: [MarkdownDiagnostic] = []
        for (rawKey, rawVal) in obj {
            let isSpot = rawKey.hasPrefix("_")
            let base = isSpot ? String(rawKey.dropFirst()) : rawKey
            if isSpot && !MarpCompat.localDirectiveKeys.contains(base) {
                out.append(MarkdownDiagnostic(line: line,
                                              message: L10n.t("未知 Marp 指令：\(rawKey)", "Unknown Marp directive: \(rawKey)"),
                                              severity: .warning))
                continue
            }
            if base == "transition" {
                let val = "\(rawVal)".trimmingCharacters(in: CharacterSet(charactersIn: "\"'")).lowercased()
                if !val.isEmpty && !MarpCompat.transitionSet.contains(val) {
                    out.append(MarkdownDiagnostic(line: line,
                                                  message: L10n.t("不支持的换页动画：\(val)", "Unsupported transition: \(val)"),
                                                  severity: .warning))
                }
            }
        }
        return out
    }
}
