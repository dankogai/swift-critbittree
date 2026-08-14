// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription
import Foundation

// The benchmark (Tests/CritBitTreeTests/BenchmarkTests.swift) and its
// swift-collections dependency are compiled only when the BENCHMARK
// environment variable is set — the same variable that enables the
// benchmark test — so normal builds and CI neither fetch nor build
// swift-collections.
let benchmark = ProcessInfo.processInfo.environment["BENCHMARK"] != nil

let package = Package(
    name: "CritBitTree",
    // the oldest OS versions whose runtime supports opaque result types
    // (`some Sequence`, used by `insertionOrder()`); Linux and other
    // non-Darwin platforms are unaffected by this list
    platforms: [
        .macOS(.v10_15), .iOS(.v13), .tvOS(.v13), .watchOS(.v6),
    ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "CritBitTree",
            targets: ["CritBitTree"]
        ),
    ],
    dependencies: benchmark ? [
        .package(url: "https://github.com/apple/swift-collections.git", from: "1.1.0"),
    ] : [],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "CritBitTree"
        ),
        .testTarget(
            name: "CritBitTreeTests",
            dependencies: ["CritBitTree"] + (benchmark ? [
                .product(name: "HashTreeCollections", package: "swift-collections"),
                .product(name: "OrderedCollections", package: "swift-collections"),
            ] : []),
            exclude: benchmark ? [] : ["BenchmarkTests.swift"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
