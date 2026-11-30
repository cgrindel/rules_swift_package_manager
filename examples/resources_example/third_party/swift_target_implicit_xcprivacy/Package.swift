// swift-tools-version:6.0

import PackageDescription

// Mirrors a Swift library that declares Required Reason APIs and adds
// PrivacyInfo.xcprivacy to its source directory without a `resources` entry.
// Since tools-version 6.0, Xcode auto-copies PrivacyInfo.xcprivacy into the
// resource bundle (SwiftPM's xcbuildFileTypes / xcprivacyCopied rule).
let package = Package(
    name: "swift-target-implicit-xcprivacy",
    platforms: [.iOS(.v15), .macOS(.v13)],
    products: [
        .library(name: "ImplicitXcprivacy", targets: ["ImplicitXcprivacy"]),
    ],
    targets: [
        .target(
            name: "ImplicitXcprivacy"
            // No `resources` entry — PrivacyInfo.xcprivacy is implicitly discovered
        ),
    ]
)
