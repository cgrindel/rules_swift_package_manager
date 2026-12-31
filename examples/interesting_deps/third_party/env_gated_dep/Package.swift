// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "EnvGatedDep",
    products: [
        .library(name: "EnvGatedDep", targets: ["EnvGatedDep"]),
    ],
    targets: [
        .target(name: "EnvGatedDep"),
    ]
)
