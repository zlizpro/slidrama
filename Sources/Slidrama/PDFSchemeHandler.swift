import AppKit
import Foundation
import PDFKit
import WebKit

/// Serves PDF page bitmaps on demand for `slidrama-pdf://page/<index>?file=...&w=...`.
/// Page images are lazily requested by Reveal (data-src) and cached in a bounded
/// NSCache so long PDFs don't keep every page bitmap in memory.
///
/// Request parsing + all `WKURLSchemeTask` callbacks happen on the main actor
/// (WKURLSchemeHandler / WKURLSchemeTask are main-actor APIs). Only the pure
/// PDF rasterization runs on a private serial queue; when it finishes we hop
/// back to main and drop the result if WebKit has since stopped the task
/// (messaging a stopped task makes WebKit throw).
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

    nonisolated(unsafe) private static let cache: NSCache<NSString, NSData> = {
        let c = NSCache<NSString, NSData>()
        c.totalCostLimit = 128 * 1024 * 1024
        c.countLimit = 80
        return c
    }()

    /// `WKURLSchemeTask` is not Sendable; box it for the background render hop.
    private struct TaskBox: @unchecked Sendable {
        let task: WKURLSchemeTask
        var id: ObjectIdentifier { ObjectIdentifier(task as AnyObject) }
    }

    /// Serial render queue — keeps heavy PDF rasterization off the main thread
    /// and bounds CPU/memory spikes while scrolling.
    private let renderQueue = DispatchQueue(label: "dev.slidrama.pdfscheme.render", qos: .userInitiated)

    /// Tasks WebKit told us to stop. Shared with the render queue so queued
    /// renders for cancelled tasks are skipped instead of rasterized.
    private let tracker = StopTracker()

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let box = TaskBox(task: urlSchemeTask)
        guard !tracker.isStopped(box.id) else { return }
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
        let keyStr = "\(file)#\(index)#\(Int(maxDim))#\(split)"
        if let cached = PDFSchemeHandler.cache.object(forKey: keyStr as NSString) {
            respond(urlSchemeTask, url: url, data: cached as Data)
            return
        }
        let renderDim = splitActive ? min(4800, maxDim * 2) : maxDim
        let tracker = self.tracker
        renderQueue.async { [weak self] in
            // Skip renders that were cancelled while queued.
            guard !tracker.isStopped(box.id) else { return }
            let data = PDFSchemeHandler.renderPage(file: file, index: index, renderDim: renderDim, split: split)
            if let data {
                PDFSchemeHandler.cache.setObject(data as NSData, forKey: keyStr as NSString, cost: data.count)
            }
            DispatchQueue.main.async {
                // Drop the result if WebKit stopped the task while we rendered.
                guard let self, !tracker.isStopped(box.id) else { return }
                if let data {
                    self.respond(box.task, url: url, data: data)
                } else {
                    self.fail(box.task)
                }
            }
        }
    }

    /// Pure rasterization — safe off the main thread (private PDFDocument).
    nonisolated private static func renderPage(file: String, index: Int, renderDim: Double, split: String) -> Data? {
        guard let doc = PDFDocument(url: URL(fileURLWithPath: file)),
              let page = doc.page(at: index) else { return nil }
        let box = page.bounds(for: .mediaBox)
        let w = max(1, box.width), h = max(1, box.height)
        let scale = CGFloat(renderDim) / max(w, h)
        let size = CGSize(width: max(1, (w * scale).rounded()), height: max(1, (h * scale).rounded()))
        let image = page.thumbnail(of: size, for: .mediaBox)
        var png: Data?
        if let tiff = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff) {
            if split != "off", let raw = rep.cgImage,
               let rect = cropRect(split: split, width: raw.width, height: raw.height),
               let cropped = raw.cropping(to: rect) {
                let cRep = NSBitmapImageRep(cgImage: cropped)
                png = cRep.representation(using: .png, properties: [:])
            } else {
                png = rep.representation(using: .png, properties: [:])
            }
        }
        return png
    }

    /// Slide-half crop rectangle in CGImage pixel coordinates (origin top-left).
    nonisolated private static func cropRect(split: String, width: Int, height: Int) -> CGRect? {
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
        tracker.mark(ObjectIdentifier(urlSchemeTask as AnyObject))
    }

    private func respond(_ task: WKURLSchemeTask, url: URL, data: Data) {
        guard !tracker.isStopped(ObjectIdentifier(task as AnyObject)) else { return }
        let response = URLResponse(url: url, mimeType: "image/png", expectedContentLength: data.count, textEncodingName: nil)
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    private func fail(_ task: WKURLSchemeTask) {
        guard !tracker.isStopped(ObjectIdentifier(task as AnyObject)) else { return }
        task.didFailWithError(NSError(domain: "dev.slidrama.pdfscheme", code: 1, userInfo: nil))
    }
}


/// Thread-safe set of stopped scheme tasks (pruned when it grows).
private final class StopTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped: [ObjectIdentifier: Date] = [:]

    func mark(_ id: ObjectIdentifier) {
        lock.lock()
        stopped[id] = Date()
        if stopped.count > 256 {
            let cutoff = Date().addingTimeInterval(-120)
            stopped = stopped.filter { $0.value > cutoff }
        }
        lock.unlock()
    }

    func isStopped(_ id: ObjectIdentifier) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped[id] != nil
    }
}
