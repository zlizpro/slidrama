import Foundation

/// Backward-compatibility helpers for the Muyan → Slidrama rename.
///
/// Old decks may still use `muyan:` frontmatter, ```muyan directive blocks,
/// `.muyan` data packages and `.muyan-*.json` sidecars; old installs keep
/// preferences in the `dev.muyan.app` domain and data in Application Support/Muyan.
enum LegacyCompat {
    static let legacyKey = "muyan"
    static let legacyFence = "```muyan"
    static let canonicalFence = "```slidrama"
    static let legacyBundleID = "dev.muyan.app"
    static let legacySupportName = "Muyan"
    static let supportName = "Slidrama"

    // MARK: - one-time migration

    static func migrateIfNeeded() {
        // Only the real app bundle shares the new preferences domain. Raw probe
        // binaries must not inherit migrated user prefs from the app domain.
        guard Bundle.main.bundleIdentifier == "dev.slidrama.app" else { return }
        migrateSupportDirectory()
        migratePreferences()
    }

    private static func supportRoot() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    }

    private static func migrateSupportDirectory() {
        let fm = FileManager.default
        guard let root = supportRoot() else { return }
        let old = root.appendingPathComponent(legacySupportName, isDirectory: true)
        let new = root.appendingPathComponent(supportName, isDirectory: true)
        guard fm.fileExists(atPath: old.path) else { return }
        if !fm.fileExists(atPath: new.path) {
            try? fm.copyItem(at: old, to: new)
            return
        }
        guard let items = try? fm.contentsOfDirectory(at: old, includingPropertiesForKeys: nil) else { return }
        for item in items {
            let dest = new.appendingPathComponent(item.lastPathComponent)
            if !fm.fileExists(atPath: dest.path) {
                try? fm.copyItem(at: item, to: dest)
            }
        }
    }

    private static func migratePreferences() {
        let standard = UserDefaults.standard
        guard let old = standard.persistentDomain(forName: legacyBundleID) else { return }
        let oldSupport = supportRoot()?.appendingPathComponent(legacySupportName).path ?? ""
        let newSupport = supportRoot()?.appendingPathComponent(supportName).path ?? ""
        for (key, value) in old {
            let newKey = key.replacingOccurrences(of: "Muyan", with: "Slidrama")
                .replacingOccurrences(of: "muyan", with: "slidrama")
            guard newKey != key else { continue }
            guard standard.object(forKey: newKey) == nil else { continue }
            standard.set(rewriteLegacyPaths(value, oldSupport: oldSupport, newSupport: newSupport), forKey: newKey)
        }
    }

    private static func rewriteLegacyPaths(_ value: Any, oldSupport: String, newSupport: String) -> Any {
        guard !oldSupport.isEmpty, oldSupport != newSupport else { return value }
        if let s = value as? String {
            return s.replacingOccurrences(of: oldSupport, with: newSupport)
        }
        if let arr = value as? [String] {
            return arr.map { $0.replacingOccurrences(of: oldSupport, with: newSupport) }
        }
        return value
    }

    // MARK: - legacy directive syntax

    /// True for a closed directive fence line: canonical ```slidrama or legacy ```muyan.
    static func isDirectiveFence(_ trimmedLine: String) -> Bool {
        trimmedLine == canonicalFence || trimmedLine == legacyFence
    }

    /// Returns the actual fence opener at the start of a slide tail, if present.
    static func fenceOpener(in tail: String) -> String? {
        if tail.hasPrefix(canonicalFence) && hasLineBoundary(tail, after: canonicalFence) { return canonicalFence }
        if tail.hasPrefix(legacyFence) && hasLineBoundary(tail, after: legacyFence) { return legacyFence }
        return nil
    }

    private static func hasLineBoundary(_ text: String, after prefix: String) -> Bool {
        let idx = text.index(text.startIndex, offsetBy: prefix.count)
        guard idx < text.endIndex else { return true }
        let c = text[idx]
        return c == "\n" || c == "\r" || c == " "
    }

    /// True for canonical `slidrama:` or legacy `muyan:` frontmatter key lines.
    static func isDeckKeyLine(_ trimmedLine: String) -> Bool {
        trimmedLine == "slidrama:" || trimmedLine == "muyan:"
    }

    // MARK: - legacy sidecar files

    /// Returns the existing sidecar URL, preferring the canonical `.slidrama-*`
    /// file and falling back to a legacy `.muyan-*` file if needed.
    static func legacySidecarURL(for fileURL: URL, suffix: String) -> URL {
        fileURL.deletingPathExtension().appendingPathExtension("muyan-\(suffix)")
    }

    static func existingSidecar(for fileURL: URL, suffix: String) -> URL? {
        let base = fileURL.deletingPathExtension()
        let canonical = base.appendingPathExtension("slidrama-\(suffix)")
        if FileManager.default.fileExists(atPath: canonical.path) { return canonical }
        let legacy = legacySidecarURL(for: fileURL, suffix: suffix)
        if FileManager.default.fileExists(atPath: legacy.path) { return legacy }
        return nil
    }

    /// After successfully writing canonical sidecars, remove the legacy duplicate
    /// so clearing/importing data cannot revive stale notes/ink/OCR later.
    static func removeLegacySidecar(for fileURL: URL, suffix: String) {
        try? FileManager.default.removeItem(at: legacySidecarURL(for: fileURL, suffix: suffix))
    }
}
