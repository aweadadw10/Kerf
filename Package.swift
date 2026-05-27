// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Lathe",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Lathe", targets: ["LatheApp"]),
        .library(name: "LatheCore", targets: ["LatheCore"]),
        .library(name: "LatheServices", targets: ["LatheServices"]),
        .library(name: "LatheData", targets: ["LatheData"]),
        .library(name: "LatheUI", targets: ["LatheUI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "2.2.0"),
    ],
    targets: [
        .executableTarget(
            name: "LatheApp",
            dependencies: [
                "LatheCore",
                "LatheServices",
                "LatheData",
                "LatheUI",
            ],
            path: "Sources/LatheApp"
        ),
        .target(
            name: "LatheCore",
            dependencies: [
                "LatheData",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
            ],
            path: "Sources/LatheCore"
        ),
        .target(
            name: "LatheServices",
            dependencies: ["LatheData", "LatheCore"],
            path: "Sources/LatheServices"
        ),
        .target(
            name: "LatheData",
            path: "Sources/LatheData"
        ),
        .target(
            name: "LatheUI",
            dependencies: [
                "LatheCore",
                "LatheServices",
                "LatheData",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
            ],
            path: "Sources/LatheUI"
        ),
        .testTarget(
            name: "LatheCoreTests",
            dependencies: ["LatheCore"],
            path: "Tests/LatheCoreTests"
        ),
        .testTarget(
            name: "LatheServicesTests",
            dependencies: ["LatheServices"],
            path: "Tests/LatheServicesTests"
        ),
    ]
)
