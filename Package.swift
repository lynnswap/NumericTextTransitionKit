// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "NumericTextTransitionKit",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
        .macCatalyst(.v18),
        .tvOS(.v18),
        .visionOS(.v2)
    ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "NumericTextTransitionKit",
            targets: ["NumericTextTransitionKit"]
        ),
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "NumericTextTransitionKit",
            swiftSettings: [
                .strictMemorySafety(),
                .defaultIsolation(nil)
            ]
        ),
        .testTarget(
            name: "NumericTextTransitionKitTests",
            dependencies: ["NumericTextTransitionKit"],
            swiftSettings: [
                .strictMemorySafety(),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
