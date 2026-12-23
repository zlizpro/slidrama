import AppKit
import WebKit

/// Renders lightweight per-slide thumbnail images offscreen using the same
/// Reveal template and bridge as the real preview. Results are delivered on
/// the main actor; the service coalesces rapid edits to the latest deck.
@MainActor
final class SlideThumbnailService {
    static let shared = SlideThumbnailService()

    /// Upper bound for cached thumbnails (LRU-ish eviction keeps memory flat
    /// across long editing sessions where every keystroke produces new keys).
    private static let maxCacheEntries = 150
    /// Release the offscreen WKWebView when idle to give its WebContent
    /// process memory back.
    private static let idleReleaseDelay: UInt64 = 60_000_000_000

    private var window: NSWindow?
    private var web: PreviewWebView?
    private var busy = false
    private var generation = 0
    private var queued: (deck: MarkdownDeck, generation: Int, completion: ([Int: NSImage]) -> Void)?
    private var current: (deck: MarkdownDeck, generation: Int, completion: ([Int: NSImage]) -> Void)?
    private var cache: [String: NSImage] = [:]
    private var cacheOrder: [String] = []
    private var idleTask: Task<Void, Never>?

    private func key(for slide: Slide) -> String {
        // Stable within a session; covers content + attributes that affect looks.
        let meta = slide.meta.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ";")
        let note = slide.notes.joined(separator: "|")
        return "\(slide.html.hashValue)-\(meta.hashValue)-\(note.hashValue)-\(slide.vertical)"
    }

    /// Drop all cached thumbnails (call when a different document is loaded).
    func invalidateAll() {
        cache.removeAll()
        cacheOrder.removeAll()
    }

    private func cachedImage(for key: String) -> NSImage? {
        guard let img = cache[key] else { return nil }
        if let idx = cacheOrder.firstIndex(of: key) {
            cacheOrder.remove(at: idx)
        }
        cacheOrder.append(key)
        return img
    }

    private func storeImage(_ img: NSImage, for key: String) {
        if cache[key] == nil { cacheOrder.append(key) }
        cache[key] = img
        while cacheOrder.count > Self.maxCacheEntries {
            let old = cacheOrder.removeFirst()
            cache.removeValue(forKey: old)
        }
    }

    func request(deck: MarkdownDeck, completion: @escaping ([Int: NSImage]) -> Void) {
        generation += 1
        queued = (deck, generation, completion)
        idleTask?.cancel()
        idleTask = nil
        if !busy { startNext() }
    }

    private func ensureWeb() {
        if web != nil { return }
        let w = NSWindow(contentRect: NSRect(x: -6000, y: -6000, width: 640, height: 360),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        let pv = PreviewWebView()
        pv.frame = NSRect(x: 0, y: 0, width: 640, height: 360)
        pv.configure()
        w.contentView = pv
        w.orderBack(nil)
        web = pv
        window = w
    }

    private func releaseWeb() {
        idleTask?.cancel()
        idleTask = nil
        window?.contentView = nil
        window?.orderOut(nil)
        window?.close()
        window = nil
        web = nil
    }

    private func scheduleIdleRelease() {
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.idleReleaseDelay)
            guard !Task.isCancelled, let self, !self.busy else { return }
            self.releaseWeb()
        }
    }

    private func startNext() {
        guard let job = queued else { return }
        queued = nil
        current = job
        busy = true
        idleTask?.cancel()
        idleTask = nil
        ensureWeb()
        waitReady(deadline: Date().addingTimeInterval(6)) { [weak self] ready in
            guard let self else { return }
            guard ready, let web = self.web else { self.finish(job, images: [:]); return }
            web.push(deck: job.deck, jumpTo: 0, demo: false, clean: false) {
                guard job.generation == self.generation else { self.snapshotNext(index: 0, images: [:], job: job); return }
                // Offscreen renderer: turn transitions off so each slide jump is
                // instant and the snapshot never catches a half-finished animation.
                web.evaluateJavaScript("(function(){try{Reveal.configure({transition:'none', backgroundTransition:'none'});}catch(e){}})()") { _, _ in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        self.snapshotNext(index: 0, images: [:], job: job)
                    }
                }
            }
        }
    }

    private func waitReady(deadline: Date, completion: @escaping (Bool) -> Void) {
        if let web, web.isPageReady { completion(true); return }
        if Date() > deadline { completion(false); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.waitReady(deadline: deadline, completion: completion)
        }
    }

    private func snapshotNext(index: Int, images: [Int: NSImage], job: (deck: MarkdownDeck, generation: Int, completion: ([Int: NSImage]) -> Void)) {
        guard let web else { finish(job, images: images); return }
        let slides = job.deck.slides
        if index >= slides.count || job.generation != generation {
            finish(job, images: images); return
        }
        let slide = slides[index]
        let k = key(for: slide)
        if let img = cachedImage(for: k) {
            var next = images; next[index] = img
            snapshotNext(index: index + 1, images: next, job: job)
            return
        }
        web.goToSlide(index, fragment: 0) { [weak self] in
            guard let self else { return }
            // Transitions are disabled for this offscreen renderer; give the
            // web process one short beat to composite the new slide, then snap.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
                guard let self, let web = self.web else { self?.finish(job, images: images); return }
                guard job.generation == self.generation else { self.finish(job, images: images); return }
                let cfg = WKSnapshotConfiguration()
                cfg.rect = web.bounds
                cfg.snapshotWidth = NSNumber(value: 320)
                web.takeSnapshot(with: cfg) { image, _ in
                    DispatchQueue.main.async {
                        var next = images
                        if job.generation == self.generation, let image {
                            self.storeImage(image, for: k)
                            next[index] = image
                        }
                        self.snapshotNext(index: index + 1, images: next, job: job)
                    }
                }
            }
        }
    }

    private func finish(_ job: (deck: MarkdownDeck, generation: Int, completion: ([Int: NSImage]) -> Void), images: [Int: NSImage]) {
        if job.generation == generation {
            job.completion(images)
        }
        busy = false
        current = nil
        if queued != nil {
            startNext()
        } else {
            scheduleIdleRelease()
        }
    }
}
