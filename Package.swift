// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SafepayDropsSDK",
    platforms: [
        .iOS(.v13),
    ],
    products: [
        .library(
            name: "SafepayDropsSDK",
            targets: ["SafepayDropsSDK"]
        ),
    ],
    targets: [
        .target(
            name: "SafepayDropsSDK"
        ),
    ]
)
