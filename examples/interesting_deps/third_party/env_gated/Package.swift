// swift-tools-version: 5.9

import Foundation
import PackageDescription

// Depends on env_gated_dep only when the extension's `env` reaches this manifest.
let envSet = ProcessInfo.processInfo.environment["INTERESTING_DEPS_ENV"] == "1"

let package = Package(
    name: "EnvGated",
    products: [
        .library(name: "EnvGated", targets: ["EnvGated"]),
    ],
    dependencies: envSet ? [.package(path: "../env_gated_dep")] : [],
    targets: [
        .target(
            name: "EnvGated",
            dependencies: envSet ? [
                .product(name: "EnvGatedDep", package: "env_gated_dep"),
            ] : []
        ),
    ]
)
