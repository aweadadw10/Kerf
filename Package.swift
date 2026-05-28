// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Kerf",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Kerf", targets: ["KerfApp"]),
        .library(name: "KerfCore", targets: ["KerfCore"]),
        .library(name: "KerfServices", targets: ["KerfServices"]),
        .library(name: "KerfData", targets: ["KerfData"]),
        .library(name: "KerfUI", targets: ["KerfUI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "2.2.0"),
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .executableTarget(
            name: "KerfApp",
            dependencies: [
                "KerfCore",
                "KerfServices",
                "KerfData",
                "KerfUI",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            path: "Sources/KerfApp"
        ),
        .target(
            name: "KerfCore",
            dependencies: [
                "KerfData",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
            ],
            path: "Sources/KerfCore"
        ),
        .target(
            name: "KerfServices",
            dependencies: ["KerfData", "KerfCore"],
            path: "Sources/KerfServices"
        ),
        .target(
            name: "KerfData",
            path: "Sources/KerfData"
        ),
        .target(
            name: "KerfUI",
            dependencies: [
                "KerfCore",
                "KerfServices",
                "KerfData",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
            ],
            path: "Sources/KerfUI",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "KerfCoreTests",
            dependencies: ["KerfCore"],
            path: "Tests/KerfCoreTests"
        ),
        .testTarget(
            name: "KerfServicesTests",
            dependencies: ["KerfServices"],
            path: "Tests/KerfServicesTests"
        ),
    ]
)
