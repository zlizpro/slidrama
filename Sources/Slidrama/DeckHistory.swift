import Foundation

/// Local version history: before each save the current on-disk content is
/// kept in Application Support (last 10 versions per document). Lets the user
/// recover from accidental deletes or bad cleanups without git.
enum DeckHistory {
    private static let keep = 10
    /// Serial queue for history I/O of large documents (never the main thread).
    private static let ioQueue = DispatchQueue(label: "dev.slidrama.history", qos: .utility)
    /// Small docs are snapshotted inline (cheap, keeps immediate visibility
    /// for tests/menus); larger ones move off the main thread.
    private static let inlineLimit = 64 * 1024

    private static func root() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("Slidrama/history", isDirectory: true)
    }

    private static func key(for url: URL) -> String {
        var hash: UInt64 = 5381
        for b in url.standardizedFileURL.path.utf8 { hash = ((hash << 5) &+ hash) &+ UInt64(b) }
        let name = url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "/", with: "_")
        return "\(name)-\(String(hash, radix: 16))"
    }

    static func dir(for document: URL) -> URL {
        root().appendingPathComponent(key(for: document), isDirectory: true)
    }

    /// Snapshot the just-saved disk contents. Call after the document has been
    /// written. Large files are snapshotted on a background serial queue so
    /// autosave never blocks the main thread with read/list/compare/write/prune.
    static func snapshotAfterSave(url: URL) {
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
        if size <= inlineLimit {
            snapshotNow(url: url)
        } else {
            ioQueue.async { snapshotNow(url: url) }
        }
    }

    private static func snapshotNow(url: URL) {
        guard FileManager.default.fileExists(atPath: url.path),
              let current = try? String(contentsOf: url, encoding: .utf8),
              !current.isEmpty else { return }
        let d = dir(for: url)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        let existing = snapshots(for: url)
        // Skip duplicates of the newest snapshot (autosave with no edits).
        if let newest = existing.first, let text = try? String(contentsOf: newest, encoding: .utf8), text == current {
            return
        }
        // Two saves inside the same millisecond must not overwrite each other.
        let base = stampString(Date())
        var file = d.appendingPathComponent(base + ".md")
        var n = 1
        while FileManager.default.fileExists(atPath: file.path) {
            // Suffix must sort *after* the plain name ("." < "b") so the
            // newest-first ordering used by `snapshots(for:)` stays correct.
            file = d.appendingPathComponent(base + "b\(n).md")
            n += 1
        }
        try? current.write(to: file, atomically: true, encoding: .utf8)
        prune(d)
    }

    /// Thread-safe sortable stamp ("yyyyMMdd-HHmmss-SSS") without per-call
    /// DateFormatter allocation.
    private static func stampString(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second, .nanosecond], from: date)
        return String(format: "%04d%02d%02d-%02d%02d%02d-%06d",
                      c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0,
                      (c.nanosecond ?? 0) / 1_000)
    }

    /// Snapshots for a document, newest first.
    static func snapshots(for url: URL) -> [URL] {
        let d = dir(for: url)
        let files = (try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.filter { $0.pathExtension == "md" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private static func prune(_ dir: URL) {
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "md" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in files.dropFirst(keep) {
            try? FileManager.default.removeItem(at: old)
        }
    }

    static func read(_ snapshot: URL) -> String? {
        try? String(contentsOf: snapshot, encoding: .utf8)
    }

    /// Human label like "今天 10:25" / "12-14 09:30".
    static func label(for snapshot: URL) -> String {
        let date = (try? snapshot.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
        let f = DateFormatter()
        f.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm:ss" : "MM-dd HH:mm"
        return f.string(from: date)
    }
}
