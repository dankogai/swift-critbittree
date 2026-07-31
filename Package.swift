// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "CritBitTree",
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "CritBitTree",
            targets: ["CritBitTree"]
        ),
    ],
    dependencies: [
        // used only by the test target, for benchmarking against
        // TreeSet/TreeDictionary
        .package(url: "https://github.com/apple/swift-collections.git", from: "1.1.0"),
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "CritBitTree"
        ),
        .testTarget(
            name: "CritBitTreeTests",
            dependencies: [
                "CritBitTree",
                .product(name: "HashTreeCollections", package: "swift-collections"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
