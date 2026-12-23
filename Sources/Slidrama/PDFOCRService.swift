import AppKit
import Foundation
import PDFKit
import Vision

/// On-device OCR for scanned PDF pages using the system Vision framework.
/// Results are cached in `<pdf>.slidrama-ocr.json` with mtime/size stamping.
enum PDFOCRService {
    static let updatedNotification = Notification.Name("SlidramaPDFOCRUpdated")

    struct CacheFile: Codable {
        var version: Int
        var mtime: Double
        var size: Int64
        var pages: [String: String]
    }

    static func sidecarURL(for pdfURL: URL) -> URL {
        pdfURL.deletingPathExtension().appendingPathExtension("slidrama-ocr.json")
    }

    private static func stamp(for pdfURL: URL) -> (mtime: Double, size: Int64)? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: pdfURL.path),
              let date = attrs[.modificationDate] as? Date,
              let size = (attrs[.size] as? NSNumber)?.int64Value else { return nil }
        return (date.timeIntervalSince1970, size)
    }

    static func load(for pdfURL: URL) -> [String: String] {
        let side = LegacyCompat.existingSidecar(for: pdfURL, suffix: "ocr.json") ?? sidecarURL(for: pdfURL)
        guard let data = try? Data(contentsOf: side),
              let file = try? JSONDecoder().decode(CacheFile.self, from: data),
              let stamp = stamp(for: pdfURL),
              abs(file.mtime - stamp.mtime) < 0.001,
              file.size == stamp.size else { return [:] }
        return file.pages.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    static func save(pages: [String: String], for pdfURL: URL) {
        guard let stamp = stamp(for: pdfURL) else { return }
        let file = CacheFile(version: 1, mtime: stamp.mtime, size: stamp.size, pages: pages)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(file) {
            try? data.write(to: sidecarURL(for: pdfURL), options: .atomic)
            LegacyCompat.removeLegacySidecar(for: pdfURL, suffix: "ocr.json")
        }
    }

    /// Reuses one parsed PDFDocument across pages of a single OCR pass (opening
    /// the whole PDF per page was O(pages × document size)). Confined to one
    /// background OCR loop; do not share between concurrent passes.
    final class Recognizer: @unchecked Sendable {
        private let doc: PDFDocument

        init?(url: URL) {
            guard let doc = PDFDocument(url: url) else { return nil }
            self.doc = doc
        }

        func recognize(pageIndex: Int, maxDimension: CGFloat = 2200) -> String? {
            guard let page = doc.page(at: pageIndex) else { return nil }
            return PDFOCRService.recognize(page: page, maxDimension: maxDimension)
        }
    }

    /// Recognize text on one PDF page. Safe to call off the main thread.
    static func recognize(url: URL, pageIndex: Int, maxDimension: CGFloat = 2200) -> String? {
        guard let doc = PDFDocument(url: url), let page = doc.page(at: pageIndex) else { return nil }
        return recognize(page: page, maxDimension: maxDimension)
    }

    private static func recognize(page: PDFPage, maxDimension: CGFloat) -> String? {
        let box = page.bounds(for: .mediaBox)
        let w = max(1, box.width), h = max(1, box.height)
        let scale = maxDimension / max(w, h)
        let size = CGSize(width: max(1, (w * scale).rounded()), height: max(1, (h * scale).rounded()))
        let image = page.thumbnail(of: size, for: .mediaBox)
        var rect = NSRect(origin: .zero, size: image.size)
        guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do { try handler.perform([request]) } catch { return nil }
        let observations = request.results ?? []
        let sorted = observations.sorted { a, b in
            let ay = a.boundingBox.midY, by = b.boundingBox.midY
            if abs(ay - by) > 0.02 { return ay > by }
            return a.boundingBox.minX < b.boundingBox.minX
        }
        let lines = sorted.compactMap { $0.topCandidates(1).first?.string }
        let text = lines.joined(separator: "\n")
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }
}
