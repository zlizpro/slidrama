// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Slidrama",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/stackotter/swift-cmark-gfm.git", from: "1.0.2"),
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.0.0"),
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
            ]
        ),
        .testTarget(name: "SlidramaTests", dependencies: ["Slidrama"]),
        .testTarget(name: "SlidramaCoreTests", dependencies: ["SlidramaCore"]),
    ]
)
