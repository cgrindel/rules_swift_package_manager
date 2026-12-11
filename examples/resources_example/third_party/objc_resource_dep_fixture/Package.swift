// swift-tools-version:5.3

import PackageDescription

// ObjcLibB depends on ObjcLibA; each must import its own accessor header.
let package = Package(
    name: "objc-resource-dep-fixture",
    products: [
        .library(name: "ObjcLibA", targets: ["ObjcLibA"]),
        .library(name: "ObjcLibB", targets: ["ObjcLibB"]),
    ],
    targets: [
        .target(
            name: "ObjcLibA",
            resources: [.copy("Resources")]
        ),
        .target(
            name: "ObjcLibB",
            dependencies: [.target(name: "ObjcLibA")],
            resources: [.copy("Resources")]
        ),
    ]
)
