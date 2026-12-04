// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RussianLocalizer",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(name: "RussianLocalizerCore", targets: ["RussianLocalizerCore"]),
        .library(name: "RussianLocalizerUI", targets: ["RussianLocalizerUI"]),
        .library(name: "RussianLocalizerKeyboard", targets: ["RussianLocalizerKeyboard"]),
        .executable(name: "RussianLocalizerNativeHost", targets: ["RussianLocalizerNativeHost"]),
    ],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-dependencies", from: "1.4.0"),
        .package(url: "https://github.com/pointfreeco/swift-custom-dump", from: "1.3.0"),
        .package(url: "https://github.com/pointfreeco/swift-snapshot-testing", from: "1.15.0"),
    ],
    targets: [
        // Core Framework - shared by all targets
        .target(
            name: "RussianLocalizerCore",
            dependencies: [
                .product(name: "Dependencies", package: "swift-dependencies"),
            ],
            path: "Sources/RussianLocalizerCore",
            resources: [
                .process("Resources/Info.plist")
            ]
        ),

        // Main App UI
        .target(
            name: "RussianLocalizerUI",
            dependencies: [
                "RussianLocalizerCore",
                .product(name: "Dependencies", package: "swift-dependencies"),
            ],
            path: "Sources/UI",
            resources: []
        ),

        // Keyboard Extension
        .target(
            name: "RussianLocalizerKeyboard",
            dependencies: [
                "RussianLocalizerCore",
            ],
            path: "Sources/RussianLocalizerKeyboard",
            resources: [
                .process("Resources/Info.plist")
            ]
        ),

        // Safari Web Extension Native Messaging Host
        .executableTarget(
            name: "RussianLocalizerNativeHost",
            dependencies: [
                "RussianLocalizerCore",
            ],
            path: "Sources/RussianLocalizerNativeHost",
            resources: [
                .process("Resources/Info.plist")
            ]
        ),

        // Tests
        .testTarget(
            name: "RussianLocalizerTests",
            dependencies: [
                "RussianLocalizerCore",
                "RussianLocalizerUI",
                "RussianLocalizerKeyboard",
                .product(name: "CustomDump", package: "swift-custom-dump"),
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ],
            path: "Tests",
            resources: []
        ),
    ]
)