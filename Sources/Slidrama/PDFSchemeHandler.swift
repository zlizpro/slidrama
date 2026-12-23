import AppKit
import Foundation
import PDFKit
import WebKit

/// Serves PDF page bitmaps on demand for `slidrama-pdf://page/<index>?file=...&w=...`.
/// Page images are lazily requested by Reveal (data-src) and cached in a bounded
/// NSCache so long PDFs don't keep every page bitmap in memory.
///
/// Rendering runs on a private serial queue (never on WebKit's scheme-handler
/// thread) and all `WKURLSchemeTask` callbacks are guarded so a task that has
/// been `stop`ped is never messaged again (WebKit throws if it is).
final class PDFSchemeHandler: NSObject, WKURLSchemeHandler {
    /// Only the currently opened PDF may be served by this scheme handler.
    private static let allowLock = NSLock()
    nonisolated(unsafe) private static var allowedPDFPaths: Set<String> = []

    static func setAllowedPDF(_ url: URL?) {
        allowLock.lock()
        defer { allowLock.unlock() }
        if let url {
            allowedPDFPaths = [url.resolvingSymlinksInPath().path]
        } else {
            allowedPDFPaths = []
        }
    }

    static func clampDimension(_ requested: Double) -> Double {
        min(2400, max(320, requested))
    }

    static func isAllowedPDF(_ path: String) -> Bool {
        allowLock.lock()
        defer { allowLock.unlock() }
        return allowedPDFPaths.contains(URL(fileURLWithPath: path).resolvingSymlinksInPath().path)
    }

    private static let cache: NSCache<NSString, NSData> = {
        let c = NSCache<NSString, NSData>()
        c.totalCostLimit = 128 * 1024 * 1024
        c.countLimit = 80
        return c
    }()

    /// Serial render queue — keeps heavy PDF rasterization off WebKit's
    /// scheme-handler thread and bounds CPU/memory spikes while scrolling.
    private let renderQueue = DispatchQueue(label: "dev.slidrama.pdfscheme.render", qos: .userInitiated)

    /// `WKURLSchemeTask` is not Sendable; box it so the render queue can own
    /// it (the task is only ever touched by this handler's serial work).
    private struct TaskBox: @unchecked Sendable {
        let task: WKURLSchemeTask
        var id: ObjectIdentifier { ObjectIdentifier(task as AnyObject) }
    }

    /// Tasks WebKit told us to stop. Guarded by `stopLock`; a stopped task is
    /// dropped silently instead of being messaged (which would throw).
    private let stopLock = NSLock()
    private var stoppedTasks: [ObjectIdentifier: Date] = [:]

    private func markStopped(_ task: WKURLSchemeTask) {
        stopLock.lock()
        stoppedTasks[ObjectIdentifier(task as AnyObject)] = Date()
        if stoppedTasks.count > 256 {
            let cutoff = Date().addingTimeInterval(-120)
            stoppedTasks = stoppedTasks.filter { $0.value > cutoff }
        }
        stopLock.unlock()
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let box = TaskBox(task: urlSchemeTask)
        renderQueue.async { [weak self] in
            guard let self, !self.isStoppedID(box.id) else { return }
            self.handleStart(box)
        }
    }

    private func isStoppedID(_ id: ObjectIdentifier) -> Bool {
        stopLock.lock()
        defer { stopLock.unlock() }
        return stoppedTasks[id] != nil
    }

    private func handleStart(_ box: TaskBox) {
        let urlSchemeTask = box.task
        guard let url = urlSchemeTask.request.url,
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let file = comps.queryItems?.first(where: { $0.name == "file" })?.value,
              let index = Int(comps.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))) else {
            fail(urlSchemeTask)
            return
        }
        guard PDFSchemeHandler.isAllowedPDF(file) else {
            fail(urlSchemeTask)
            return
        }
        let requestedDim = Double(comps.queryItems?.first(where: { $0.name == "w" })?.value ?? "1600") ?? 1600
        // Clamp attacker-controlled dimensions; split pages render at 2x.
        let maxDim = PDFSchemeHandler.clampDimension(requestedDim)
        let splitRaw = comps.queryItems?.first(where: { $0.name == "split" })?.value ?? "off"
        let split = ["off", "notesRight", "notesLeft", "notesTop", "notesBottom"].contains(splitRaw) ? splitRaw : "off"
        let splitActive = split != "off"
        let key = "\(file)#\(index)#\(Int(maxDim))#\(split)" as NSString
        if let cached = PDFSchemeHandler.cache.object(forKey: key) {
            respond(urlSchemeTask, url: url, data: cached as Data)
            return
        }
        guard let doc = PDFDocument(url: URL(fileURLWithPath: file)),
              let page = doc.page(at: index) else {
            fail(urlSchemeTask)
            return
        }
        // The page render can be slow; bail out if WebKit stopped us meanwhile.
        guard !isStoppedID(box.id) else { return }
        let box = page.bounds(for: .mediaBox)
        let w = max(1, box.width), h = max(1, box.height)
        // Split notes render the full page at 2x so the visible slide half keeps full resolution.
        let renderDim = splitActive ? min(4800, maxDim * 2) : maxDim
        let scale = CGFloat(renderDim) / max(w, h)
        let size = CGSize(width: max(1, (w * scale).rounded()), height: max(1, (h * scale).rounded()))
        let image = page.thumbnail(of: size, for: .mediaBox)
        var png: Data?
        if let tiff = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff) {
            if splitActive, let raw = rep.cgImage,
               let rect = PDFSchemeHandler.cropRect(split: split, width: raw.width, height: raw.height),
               let cropped = raw.cropping(to: rect) {
                let cRep = NSBitmapImageRep(cgImage: cropped)
                png = cRep.representation(using: .png, properties: [:])
            } else {
                png = rep.representation(using: .png, properties: [:])
            }
        }
        guard let data = png else { fail(urlSchemeTask); return }
        PDFSchemeHandler.cache.setObject(data as NSData, forKey: key, cost: data.count)
        respond(urlSchemeTask, url: url, data: data)
    }

    /// Slide-half crop rectangle in CGImage pixel coordinates (origin top-left).
    private static func cropRect(split: String, width: Int, height: Int) -> CGRect? {
        let w = CGFloat(width), h = CGFloat(height)
        switch split {
        case "notesRight": return CGRect(x: 0, y: 0, width: w / 2, height: h)          // slide = left half
        case "notesLeft": return CGRect(x: w / 2, y: 0, width: w / 2, height: h)        // slide = right half
        case "notesTop": return CGRect(x: 0, y: h / 2, width: w, height: h / 2)         // slide = bottom half
        case "notesBottom": return CGRect(x: 0, y: 0, width: w, height: h / 2)          // slide = top half
        default: return nil
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        markStopped(urlSchemeTask)
    }

    private func respond(_ task: WKURLSchemeTask, url: URL, data: Data) {
        deliver(task) {
            let response = URLResponse(url: url, mimeType: "image/png", expectedContentLength: data.count, textEncodingName: nil)
            task.didReceive(response)
            task.didReceive(data)
            task.didFinish()
        }
    }

    private func fail(_ task: WKURLSchemeTask) {
        deliver(task) {
            task.didFailWithError(NSError(domain: "dev.slidrama.pdfscheme", code: 1, userInfo: nil))
        }
    }

    /// Call a task callback only while holding `stopLock` and only if the task
    /// has not been stopped — guarantees `stop()` cannot interleave between
    /// the check and the callback.
    private func deliver(_ task: WKURLSchemeTask, _ body: () -> Void) {
        stopLock.lock()
        defer { stopLock.unlock() }
        if stoppedTasks[ObjectIdentifier(task as AnyObject)] != nil { return }
        body()
    }
}
