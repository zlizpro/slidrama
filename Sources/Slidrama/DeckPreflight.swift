import Foundation

struct PreflightIssue {
    enum Severity: String { case error = "❌", warning = "⚠️", info = "ℹ️" }
    let severity: Severity
    let slide: Int?
    let message: String
}

/// Lightweight pre-export audit: empty slides, missing local images/links,
/// duplicate titles, and slides detected as overflowing the safe area.
enum DeckPreflight {
    // Precompiled regexes (were compiled per slide per check).
    private static let bulletRE = re(#"<li[^>]*>"#, options: .caseInsensitive)
    private static let imgSrcRE = re(#"<img[^>]+src=["']([^"']+)["']"#, options: .caseInsensitive)
    private static let bgImageRE = re(#"background-image\s*:\s*url\(['"]?([^'")]+)"#)
    private static let fontSizeRE = re(#"font-size\s*:\s*([0-9.]+)\s*px"#, options: .caseInsensitive)
    private static let imgTagRE = re(#"<img\b[^>]*>"#, options: .caseInsensitive)
    private static let mediaSrcRE = re(#"<(?:video|audio|source)[^>]+src=["']([^"']+)["']"#, options: .caseInsensitive)
    private static let localLinkRE = re(#"(?<!!)\[[^\]]*\]\(([^)\s]+)"#)
    private static let headingRE = re(#"<h[1-6][^>]*>([\s\S]*?)</h[1-6]>"#, options: .caseInsensitive)

    private static func re(_ pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: options)
    }

    static func check(text: String, fileURL: URL?, overflowSlides: Set<Int> = [], deck: MarkdownDeck? = nil) -> [PreflightIssue] {
        let parsed = deck ?? MarkdownPipeline.render(text: text)
        let baseDir = fileURL?.deletingLastPathComponent()
        var issues: [PreflightIssue] = []
        var seenTitles: [String: Int] = [:]

        for (idx, slide) in parsed.slides.enumerated() {
            let n = idx + 1
            issues += contentIssues(html: slide.html, n: n)
            issues += assetIssues(slide: slide, html: slide.html, baseDir: baseDir, n: n)
            if let vis = slide.visibility {
                if vis == "hidden" {
                    issues.append(PreflightIssue(severity: .info, slide: n, message: "第 \(n) 页设为隐藏（hidden），播放时会跳过"))
                } else if vis == "uncounted" {
                    issues.append(PreflightIssue(severity: .info, slide: n, message: "第 \(n) 页不计数（uncounted），不计入页码总数"))
                }
            }
            issues += linkIssues(text: text, parsed: parsed, idx: idx, baseDir: baseDir, n: n)
            issues += titleIssues(html: slide.html, n: n, seenTitles: &seenTitles)
            if overflowSlides.contains(idx) {
                issues.append(PreflightIssue(severity: .warning, slide: n, message: "第 \(n) 页内容可能溢出安全区（可尝试 autoScaling: true 或精简内容）"))
            }
        }
        if !parsed.slides.isEmpty && parsed.slides.allSatisfy({ $0.notes.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }) {
            issues.append(PreflightIssue(severity: .info, slide: nil, message: "整份演示还没有演讲者备注，可在每页写 <!-- 备注 -->"))
        }
        issues += diagnosticIssues(parsed.diagnostics)
        return issues
    }

    /// 1. empty slide / long text / many bullets / tiny font / missing alt.
    private static func contentIssues(html: String, n: Int) -> [PreflightIssue] {
        var issues: [PreflightIssue] = []
        let plain = html
            .replacingOccurrences(of: "<style[\\s\\S]*?</style>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "<aside[\\s\\S]*?</aside>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if plain.isEmpty { issues.append(PreflightIssue(severity: .warning, slide: n, message: "第 \(n) 页没有可见内容")) }
        if plain.count > 180 {
            issues.append(PreflightIssue(severity: .info, slide: n, message: "第 \(n) 页文字较多（\(plain.count) 字），建议精简或拆分为两页"))
        }
        let htmlNS = html as NSString
        let htmlRange = NSRange(location: 0, length: htmlNS.length)
        if let bulletRE {
            let bulletCount = bulletRE.numberOfMatches(in: html, range: htmlRange)
            if bulletCount > 6 {
                issues.append(PreflightIssue(severity: .info, slide: n, message: "第 \(n) 页要点较多（\(bulletCount) 条），建议分页或合并"))
            }
        }
        if let fsRe = fontSizeRE {
            var smallest = Double.greatestFiniteMagnitude
            for m in fsRe.matches(in: html, range: htmlRange) {
                if let v = Double(htmlNS.substring(with: m.range(at: 1))) { smallest = min(smallest, v) }
            }
            if smallest < 16 {
                issues.append(PreflightIssue(severity: .warning, slide: n, message: "第 \(n) 页存在较小字号（\(Int(smallest))px < 16px），可能影响投影可读性"))
            }
        }
        if let imgRe = imgTagRE {
            for m in imgRe.matches(in: html, range: htmlRange) {
                let tag = htmlNS.substring(with: m.range)
                if !tag.lowercased().contains("alt=") {
                    issues.append(PreflightIssue(severity: .info, slide: n, message: "第 \(n) 页图片缺少替代文字（alt）"))
                }
            }
        }
        return issues
    }

    /// 2. missing local images / media, remote background iframe reminder.
    private static func assetIssues(slide: Slide, html: String, baseDir: URL?, n: Int) -> [PreflightIssue] {
        var issues: [PreflightIssue] = []
        let htmlNS = html as NSString
        let htmlRange = NSRange(location: 0, length: htmlNS.length)

        var imgSources: [String] = []
        if let re = imgSrcRE {
            imgSources += re.matches(in: html, range: htmlRange).map { htmlNS.substring(with: $0.range(at: 1)) }
        }
        if let bg = slide.meta["data-background-image"], !bg.isEmpty { imgSources.append(bg) }
        if let re = bgImageRE {
            imgSources += re.matches(in: html, range: htmlRange).map { htmlNS.substring(with: $0.range(at: 1)) }
        }
        issues += missingLocalFiles(imgSources, baseDir: baseDir, n: n, label: "图片不存在")

        var mediaSources: [String] = []
        if let re = mediaSrcRE {
            mediaSources += re.matches(in: html, range: htmlRange).map { htmlNS.substring(with: $0.range(at: 1)) }
        }
        if let bgVideo = slide.meta["data-background-video"], !bgVideo.isEmpty {
            mediaSources += bgVideo.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        issues += missingLocalFiles(mediaSources, baseDir: baseDir, n: n, label: "媒体文件不存在")

        if let bgIframe = slide.meta["data-background-iframe"], isRemote(bgIframe) {
            issues.append(PreflightIssue(severity: .info, slide: n, message: "第 \(n) 页使用在线背景 iframe，演示时需要联网：\(bgIframe)"))
        }
        return issues
    }

    private static func missingLocalFiles(_ sources: [String], baseDir: URL?, n: Int, label: String) -> [PreflightIssue] {
        guard let baseDir else { return [] }
        var issues: [PreflightIssue] = []
        for src in Array(Set(sources)) {
            if isRemote(src) || src.hasPrefix("slidrama-pdf:") || src.hasPrefix("/") { continue }
            let path = baseDir.appendingPathComponent(src).path
            if !FileManager.default.fileExists(atPath: path) {
                issues.append(PreflightIssue(severity: .warning, slide: n, message: "第 \(n) 页\(label)：\(src)"))
            }
        }
        return issues
    }

    /// 3. missing local links (from the slide's markdown source slice).
    private static func linkIssues(text: String, parsed: MarkdownDeck, idx: Int, baseDir: URL?, n: Int) -> [PreflightIssue] {
        guard let baseDir, let re = localLinkRE,
              let start = MarkdownPipeline.slideStartOffset(idx, in: text) else { return [] }
        let ns = text as NSString
        let end = idx + 1 < parsed.slides.count
            ? (MarkdownPipeline.slideStartOffset(idx + 1, in: text) ?? ns.length)
            : ns.length
        guard start < end else { return [] }
        var issues: [PreflightIssue] = []
        let slice = ns.substring(with: NSRange(location: start, length: end - start))
        let sns = slice as NSString
        for m in re.matches(in: slice, range: NSRange(location: 0, length: sns.length)) {
            let target = sns.substring(with: m.range(at: 1))
            if target.hasPrefix("#") || isRemote(target) || target.hasPrefix("mailto:") || target.hasPrefix("tel:") { continue }
            let clean = target.components(separatedBy: "#").first ?? target
            if clean.isEmpty { continue }
            let path = baseDir.appendingPathComponent(clean).path
            if !FileManager.default.fileExists(atPath: path) {
                issues.append(PreflightIssue(severity: .warning, slide: n, message: "第 \(n) 页链接目标不存在：\(target)"))
            }
        }
        return issues
    }

    /// 4. duplicate/long titles.
    private static func titleIssues(html: String, n: Int, seenTitles: inout [String: Int]) -> [PreflightIssue] {
        guard let re = headingRE else { return [] }
        let ns = html as NSString
        guard let m = re.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)) else { return [] }
        let raw = ns.substring(with: m.range(at: 1))
        let title = raw.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return [] }
        var issues: [PreflightIssue] = []
        if title.count > 24 {
            issues.append(PreflightIssue(severity: .info, slide: n, message: "第 \(n) 页标题较长（\(title.count) 字），建议控制在 24 字以内"))
        }
        if let first = seenTitles[title] {
            issues.append(PreflightIssue(severity: .warning, slide: n, message: "第 \(n) 页标题与第 \(first) 页重复：\(title)"))
        } else {
            seenTitles[title] = n
        }
        return issues
    }

    /// Directive diagnostics from the parser.
    private static func diagnosticIssues(_ diagnostics: [DirectiveDiagnostic]) -> [PreflightIssue] {
        diagnostics.map { d in
            let sev: PreflightIssue.Severity
            switch d.severity {
            case .error: sev = .error
            case .warning: sev = .warning
            case .info: sev = .info
            }
            let prefix = "[\(d.source.rawValue)]"
            let slide = d.slideIndex.map { $0 + 1 }
            let linePart = d.line.map { L10n.t(" 第\($0)行", " line \($0)") } ?? ""
            return PreflightIssue(severity: sev, slide: slide, message: "\(prefix) \(d.message)（\(d.key)\(linePart)）")
        }
    }

    private static func isRemote(_ s: String) -> Bool {
        let lower = s.lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("data:") || lower.hasPrefix("//")
    }

    static func reportText(_ issues: [PreflightIssue]) -> String {
        if issues.isEmpty { return "✅ 全部通过，没有发现明显问题。" }
        return issues.map { issue in "\(issue.severity.rawValue) \(issue.message)" }.joined(separator: "\n")
    }
}
