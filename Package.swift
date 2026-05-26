// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "TailnetKit",
    platforms: [
        .iOS(.v15),
        .macOS("15.0")
    ],
    products: [
        .library(
            name: "TailnetKit",
            targets: ["TailnetKit"]
        )
    ],
    targets: [
        .target(
            name: "TailnetKit",
            dependencies: [
                .target(name: "CTailscale", condition: .when(platforms: [.iOS, .macOS]))
            ]
        ),
        .binaryTarget(
            name: "CTailscale",
            path: "Vendor/CTailscale.xcframework"
        ),
        .testTarget(
            name: "TailnetKitTests",
            dependencies: ["TailnetKit"]
        )
    ],
    swiftLanguageVersions: [.v5]
)
