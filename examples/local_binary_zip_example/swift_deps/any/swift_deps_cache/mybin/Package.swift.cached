// swift-tools-version: 5.7

import PackageDescription

// Mixed package: a local binaryTarget (.zip) and a source target that wraps it.
let package = Package(
    name: "mybin",
    products: [
        .library(name: "MyBin", targets: ["MyBin"]),
        .library(name: "MyWrapper", targets: ["MyWrapper"]),
    ],
    targets: [
        .binaryTarget(name: "MyBin", path: "MyBin.zip"),
        .target(name: "MyWrapper", dependencies: ["MyBin"]),
    ]
)
