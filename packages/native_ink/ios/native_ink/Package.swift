// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "native_ink",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "native-ink", targets: ["native_ink"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "native_ink",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
