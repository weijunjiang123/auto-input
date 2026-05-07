// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "AutoInput",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "AutoInputCore", targets: ["AutoInputCore"]),
        .executable(name: "AutoInput", targets: ["AutoInput"]),
        .executable(name: "AutoInputCoreTests", targets: ["AutoInputCoreTests"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.9.1")
    ],
    targets: [
        .target(name: "AutoInputCore"),
        .executableTarget(
            name: "AutoInput",
            dependencies: [
                "AutoInputCore",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .executableTarget(
            name: "AutoInputCoreTests",
            dependencies: ["AutoInputCore"],
            path: "Tests/AutoInputCoreTests"
        )
    ]
)
