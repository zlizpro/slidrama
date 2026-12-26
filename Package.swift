// swift-tools-version: 6.0
import Foundation
import PackageDescription

// Smoke probes (DebugProbes.swift, ~7k lines) are compiled in for debug
// builds and for release builds only when SLIDRAMA_SMOKE=1 is set in the
// environment (`SLIDRAMA_SMOKE=1 swift build -c release`). Shipping release
// builds (`Scripts/build_app.sh`, plain `swift build -c release`) exclude them.
let includeSmokeProbes = ProcessInfo.processInfo.environment["SLIDRAMA_SMOKE"] == "1"

let package = Package(
    name: "Slidrama",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/stackotter/swift-cmark-gfm.git", from: "1.0.2"),
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.0.0"),
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.9.1"),
    ],
    targets: [
        .target(name: "FSEventsShim"),
        .target(name: "SlidramaCore"),
        .executableTarget(
            name: "Slidrama",
            dependencies: [
                "FSEventsShim",
                "SlidramaCore",
                .product(name: "CMarkGFM", package: "swift-cmark-gfm"),
                .product(name: "Yams", package: "Yams"),
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            swiftSettings: includeSmokeProbes ? [.define("SLIDRAMA_SMOKE")] : []
        ),
        .testTarget(name: "SlidramaTests", dependencies: ["Slidrama"]),
        .testTarget(name: "SlidramaCoreTests", dependencies: ["SlidramaCore"]),
    ]
)
