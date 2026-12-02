// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "HUAWEI-GoPlay-macOS",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "GoPlayCore", targets: ["GoPlayCore"]),
        .executable(name: "goplay-cli", targets: ["GoPlayCLI"]),
        .executable(name: "GoPlayApp", targets: ["GoPlayApp"]),
    ],
    targets: [
        .target(
            name: "GoPlayCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("Foundation"),
            ]
        ),
        .executableTarget(
            name: "GoPlayCLI",
            dependencies: ["GoPlayCore"]
        ),
        .executableTarget(
            name: "GoPlayApp",
            dependencies: ["GoPlayCore"],
            resources: [
                .copy("Resources")
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
            ]
        ),
        .testTarget(
            name: "GoPlayCoreTests",
            dependencies: ["GoPlayCore"]
        ),
    ]
)
