import XCTest
@testable import Slidrama

final class UpdateCheckerTests: XCTestCase {
    func testVersionComparison() {
        XCTAssertTrue(UpdateChecker.versionIsNewer("v0.35.2", than: "0.35.1"))
        XCTAssertTrue(UpdateChecker.versionIsNewer("0.36.0", than: "0.35.9"))
        XCTAssertTrue(UpdateChecker.versionIsNewer("1.0", than: "0.35.1"))
        XCTAssertTrue(UpdateChecker.versionIsNewer("v0.10.0", than: "0.9.9"))
        XCTAssertFalse(UpdateChecker.versionIsNewer("v0.35.1", than: "0.35.1"))
        XCTAssertFalse(UpdateChecker.versionIsNewer("0.35.0", than: "0.35.1"))
        XCTAssertFalse(UpdateChecker.versionIsNewer("0.9.9", than: "0.10.0"))
    }

    func testNormalizedVersionStripsLeadingV() {
        XCTAssertEqual(UpdateChecker.normalizedVersion("v0.35.1"), "0.35.1")
        XCTAssertEqual(UpdateChecker.normalizedVersion(" V1.2.3 "), "1.2.3")
        XCTAssertEqual(UpdateChecker.normalizedVersion("0.35.1"), "0.35.1")
    }

    func testUpdateCheckerRepoPointsToRealRepo() {
        XCTAssertEqual(UpdateChecker.repoSlug, "zlizpro/slidrama")
        XCTAssertEqual(UpdateChecker.latestReleaseURL.absoluteString,
                       "https://github.com/zlizpro/slidrama/releases/latest")
    }

    func testAutoCheckUpdateDefaultAndPersistence() {
        let key = "slidrama.autoCheckUpdate"
        let old = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertTrue(SettingsStore.autoCheckUpdate) // default on
        SettingsStore.autoCheckUpdate = false
        XCTAssertFalse(SettingsStore.autoCheckUpdate)
        if let old { UserDefaults.standard.set(old, forKey: key) }
        else { UserDefaults.standard.removeObject(forKey: key) }
    }
}
