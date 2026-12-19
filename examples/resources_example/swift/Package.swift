// swift-tools-version: 5.7

import PackageDescription

let package = Package(
    name: "resources_example",
    dependencies: [
        .package(path: "../third_party/another_package_with_resources"),
        .package(path: "../third_party/app_lovin_sdk"),
        .package(path: "../third_party/c_package_with_resources"),
        .package(path: "../third_party/implicit_resource_localization"),
        .package(path: "../third_party/objc_resource_dep_fixture"),
        .package(path: "../third_party/package_with_resources"),
        .package(path: "../third_party/package_with_resources_swift_6"),
        .package(path: "../third_party/swift_target_implicit_xcprivacy"),
        .package(url: "https://github.com/Iterable/swift-sdk", from: "6.7.5"),
        .package(url: "https://github.com/SDWebImage/SDWebImageSwiftUI.git", from: "3.1.4"),
        .package(url: "https://github.com/google/GoogleSignIn-iOS", from: "10.1.0"),
        .package(
            url: "https://github.com/GoogleCloudPlatform/recaptcha-enterprise-mobile-sdk",
            from: "18.10.0"
        ),
    ]
)
