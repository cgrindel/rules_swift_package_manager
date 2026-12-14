// swift-tools-version: 5.7

import PackageDescription

let package = Package(
    name: "MySwiftPackage",
    products: [
        .executable(name: "my-executable", targets: ["MyExecutable"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.2"),
    ],
    targets: [
        .executableTarget(
            name: "MyExecutable",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                "MyLibrary",
            ],
            path: "Sources/MyExecutable",
            exclude: ["BUILD.bazel"]
        ),
        .target(
            name: "MyLibrary",
            dependencies: [],
            path: "Sources/MyLibrary",
            exclude: ["BUILD.bazel"]
        ),
        .testTarget(
            name: "MyLibraryTests",
            dependencies: ["MyLibrary"],
            path: "Tests/MyLibraryTests",
            exclude: ["BUILD.bazel"]
        ),
    ]
)
