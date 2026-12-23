import XCTest
@testable import Slidrama

/// Regression tests for the 2026-12-23 audit fixes (batch 1 & 2).
@MainActor
final class AuditRegressionTests: XCTestCase {

    func testRemoteServerConfigIsThreadSafeAndRoleResolves() {
        let server = RemoteControlServer(port: 18999)
        // Concurrent config writes must not race/crash: all mutable state is
        // confined to the server queue, setters hop onto it safely.
        let group = DispatchGroup()
        for i in 0..<20 {
            DispatchQueue.global().async(group: group) {
                server.setPairingCode("12345\(i % 10)", expiresAt: Date())
                server.setTrustedTokens(["tok\(i)"])
                server.setRoles(["tok\(i)": i % 2 == 0 ? "presenter" : "audience"])
            }
        }
        group.wait()
        server.updateState("{\"index\":1}")
        server.clearPairingExpiry()
        server.stop()
        XCTAssertEqual(server.role(for: "missing"), "presenter")
    }

    func testLANShareAsyncStartServesPageAndState() async throws {
        let state = LANShareState()
        state.update(3)
        let server = LANShareServer(html: Data("<html><body><h1>LAN OK</h1></body></html>".utf8))
        server.stateProvider = { state.json() }
        let info: (port: UInt16, token: String) = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<(port: UInt16, token: String), Error>) in
            server.start { result in
                switch result {
                case .success(let v): cont.resume(returning: v)
                case .failure(let e): cont.resume(throwing: e)
                }
            }
        }
        XCTAssertGreaterThan(info.port, 0)
        XCTAssertEqual(info.token.count, 64)
        let base = "http://127.0.0.1:\(info.port)/s/\(info.token)"
        let (pageData, _) = try await URLSession.shared.data(from: URL(string: base + "/")!)
        XCTAssertTrue(String(decoding: pageData, as: UTF8.self).contains("LAN OK"))
        let (stateData, _) = try await URLSession.shared.data(from: URL(string: base + "/state")!)
        XCTAssertTrue(String(decoding: stateData, as: UTF8.self).contains("\"index\":3"))
        let (_, resp) = try await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(info.port)/")!)
        XCTAssertEqual((resp as? HTTPURLResponse)?.statusCode, 404)
        server.stop()
    }

    func testPDFSchemeHandlerAllowlistAndClamp() {
        let url = URL(fileURLWithPath: "/tmp/audit-test.pdf")
        PDFSchemeHandler.setAllowedPDF(url)
        XCTAssertTrue(PDFSchemeHandler.isAllowedPDF(url.path))
        XCTAssertFalse(PDFSchemeHandler.isAllowedPDF("/tmp/other.pdf"))
        PDFSchemeHandler.setAllowedPDF(nil)
        XCTAssertFalse(PDFSchemeHandler.isAllowedPDF(url.path))
        XCTAssertEqual(PDFSchemeHandler.clampDimension(10), 320)
        XCTAssertEqual(PDFSchemeHandler.clampDimension(99999), 2400)
    }

    func testDeckHistorySnapshotAfterSaveKeepsLatest() throws {
        let tmp = URL(fileURLWithPath: "/tmp/slidrama_audit_hist_\(UUID().uuidString).md")
        defer {
            try? FileManager.default.removeItem(at: tmp)
            try? FileManager.default.removeItem(at: DeckHistory.dir(for: tmp))
        }
        try "# v0".write(to: tmp, atomically: true, encoding: .utf8)
        DeckHistory.snapshotAfterSave(url: tmp)
        try "# v1".write(to: tmp, atomically: true, encoding: .utf8)
        DeckHistory.snapshotAfterSave(url: tmp)
        let snaps = DeckHistory.snapshots(for: tmp)
        XCTAssertGreaterThanOrEqual(snaps.count, 2)
        XCTAssertEqual(DeckHistory.read(snaps[0]), "# v1")
    }
}
