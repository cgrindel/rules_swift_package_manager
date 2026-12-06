// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "greeter_module",
    dependencies: [
        .package(url: "https://github.com/apple/swift-log", from: "1.6.0"),
    ],
    targets: [
        .target(
            name: "Greeter",
            dependencies: [
                .product(name: "Logging", package: "swift-log"),
            ],
            path: "Sources/Greeter",
            exclude: ["BUILD.bazel"]
        ),
    ]
)
