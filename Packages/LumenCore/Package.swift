// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LumenCore",
    platforms: [
        .iOS(.v17),
        .tvOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "LumenCore",
            targets: ["LumenCore"]
        )
    ],
    targets: [
        .target(
            name: "LumenCore",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
