import Foundation
import Sparkle

/// Sparkle 2 自动更新封装（appcast: https://zlizpro.github.io/slidrama/appcast.xml）。
/// 更新私钥：~/.config/slidrama/sparkle_private_key（EdDSA）；公钥在 Info.plist SUPublicEDKey。
@MainActor
final class SparkleUpdater {
    static let shared = SparkleUpdater()

    private var controller: SPUStandardUpdaterController?

    private init() {}

    private func ensureStarted() -> SPUStandardUpdaterController {
        if let c = controller { return c }
        let c = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        controller = c
        return c
    }

    /// 幂等启动；正常启动时由 AppDelegate 调用。
    func start() {
        _ = ensureStarted()
    }

    var automaticallyChecksForUpdates: Bool {
        get { ensureStarted().updater.automaticallyChecksForUpdates }
        set { ensureStarted().updater.automaticallyChecksForUpdates = newValue }
    }

    func checkForUpdates() {
        ensureStarted().checkForUpdates(nil)
    }
}
