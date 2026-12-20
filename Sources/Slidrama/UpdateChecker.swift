import Foundation

extension Notification.Name {
    /// Posted on the main queue whenever the About tab's update-check state changes.
    static let slidramaUpdateStateChanged = Notification.Name("SlidramaUpdateStateChanged")
}

/// Result of comparing the installed app against the latest GitHub release.
struct UpdateCheckOutcome: Sendable {
    let latestVersion: String
    let currentVersion: String
    let releaseURL: URL
    let hasUpdate: Bool
}

enum UpdateCheckState {
    case idle
    case checking
    case upToDate(current: String)
    case available(latest: String, current: String, releaseURL: URL)
    case failed(String)
}

enum UpdateCheckError: LocalizedError {
    case noReleaseFound
    case badResponse

    var errorDescription: String? {
        switch self {
        case .noReleaseFound:
            return L10n.t("没有找到发布记录", "No release found")
        case .badResponse:
            return L10n.t("服务器响应异常", "Unexpected server response")
        }
    }
}

/// Checks GitHub Releases without Sparkle/appcast. The primary path follows the
/// `releases/latest` redirect (no API rate limit); the REST API is a fallback.
enum UpdateChecker {
    static let repoSlug = "zlizpro/slidrama"
    static let repoURL = URL(string: "https://github.com/\(repoSlug)")!
    static let releasesURL = URL(string: "https://github.com/\(repoSlug)/releases")!
    static let latestReleaseURL = URL(string: "https://github.com/\(repoSlug)/releases/latest")!
    static let licenseURL = URL(string: "https://github.com/\(repoSlug)/blob/main/LICENSE")!

    static func currentVersion() -> String {
        if let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
           !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return v
        }
        return "0.36.0"
    }

    /// Strips a leading `v`/`V` and whitespace from a release tag.
    static func normalizedVersion(_ tag: String) -> String {
        var s = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        while let first = s.first, first == "v" || first == "V" {
            s.removeFirst()
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func versionComponents(_ version: String) -> [Int] {
        normalizedVersion(version)
            .split(separator: ".", omittingEmptySubsequences: true)
            .map { part in
                let digits = part.prefix(while: { $0.isNumber })
                return Int(digits) ?? 0
            }
    }

    /// Semantic comparison: only a strictly newer version is an update.
    static func versionIsNewer(_ a: String, than b: String) -> Bool {
        let x = versionComponents(a)
        let y = versionComponents(b)
        for i in 0..<max(x.count, y.count) {
            let xv = i < x.count ? x[i] : 0
            let yv = i < y.count ? y[i] : 0
            if xv != yv { return xv > yv }
        }
        return false
    }

    static func latestRelease() async throws -> UpdateCheckOutcome {
        let current = currentVersion()
        do {
            return try await fetchViaRedirect(current: current)
        } catch {
            return try await fetchViaAPI(current: current)
        }
    }

    private static func makeOutcome(tag: String, releaseURL: URL, current: String) -> UpdateCheckOutcome {
        let latest = normalizedVersion(tag)
        return UpdateCheckOutcome(
            latestVersion: latest,
            currentVersion: current,
            releaseURL: releaseURL,
            hasUpdate: versionIsNewer(latest, than: current))
    }

    private static func fetchViaRedirect(current: String) async throws -> UpdateCheckOutcome {
        var req = URLRequest(url: latestReleaseURL, timeoutInterval: 8)
        req.setValue("Slidrama/\(current)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard let finalURL = resp.url else { throw UpdateCheckError.badResponse }
        let final = finalURL.absoluteString
        guard let r = final.range(of: "/releases/tag/") else { throw UpdateCheckError.noReleaseFound }
        var rawTag = String(final[r.upperBound...])
        if let cut = rawTag.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) {
            rawTag = String(rawTag[..<cut])
        }
        rawTag = rawTag.removingPercentEncoding ?? rawTag
        let latest = normalizedVersion(rawTag)
        guard !latest.isEmpty else { throw UpdateCheckError.noReleaseFound }
        let release = URL(string: "https://github.com/\(repoSlug)/releases/tag/\(rawTag)") ?? latestReleaseURL
        return makeOutcome(tag: latest, releaseURL: release, current: current)
    }

    private static func fetchViaAPI(current: String) async throws -> UpdateCheckOutcome {
        let apiURL = URL(string: "https://api.github.com/repos/\(repoSlug)/releases/latest")!
        var req = URLRequest(url: apiURL, timeoutInterval: 8)
        req.setValue("Slidrama/\(current)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw UpdateCheckError.badResponse
        }
        struct Payload: Decodable {
            let tag_name: String
            let html_url: String?
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              !payload.tag_name.isEmpty else {
            throw UpdateCheckError.noReleaseFound
        }
        let release = payload.html_url.flatMap(URL.init(string:)) ?? latestReleaseURL
        return makeOutcome(tag: payload.tag_name, releaseURL: release, current: current)
    }
}
