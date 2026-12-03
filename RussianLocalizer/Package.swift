// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RussianLocalizer",
    platforms: [
        .iOS(.v18),
        .visionOS(.v2)
    ],
    products: [
        .library(name: "RussianLocalizerCore", targets: ["RussianLocalizerCore"]),
        .library(name: "RussianLocalizerUI", targets: ["RussianLocalizerUI"])
    ],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-dependencies", from: "1.4.0"),
        .package(url: "https://github.com/pointfreeco/swift-custom-dump", from: "1.3.0"),
    ],
    targets: [
        .target(
            name: "RussianLocalizerCore",
            dependencies: [
                .product(name: "Dependencies", package: "swift-dependencies"),
            ],
            path: "Sources/Core"
        ),
        .target(
            name: "RussianLocalizerUI",
            dependencies: [
                "RussianLocalizerCore",
                .product(name: "Dependencies", package: "swift-dependencies"),
            ],
            path: "Sources/UI",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "RussianLocalizerTests",
            dependencies: [
                "RussianLocalizerCore",
                "RussianLocalizerUI",
                .product(name: "CustomDump", package: "swift-custom-dump"),
            ],
            path: "Tests"
        ),
    ]
)