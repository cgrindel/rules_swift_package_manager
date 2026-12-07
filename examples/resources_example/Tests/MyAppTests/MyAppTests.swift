import AppLovinSDKResources
import CLibWithResources
import CoolUI
import CoreData
import ImplicitXcprivacy
@testable import IterableSDK
import ObjcLibA
import ObjcLibB
import SwiftUI
import XCTest

class MyAppTests: XCTestCase {
    func test_CoolStuff_title_doesNotFail() throws {
        let actual = CoolStuff.title()
        XCTAssertNotNil(actual)
    }

    func test_CoolStuff_bundleName() {
        let bundle = Bundle.bundle(named: "package-with-resources_CoolUI")
        XCTAssertNotNil(bundle)
    }

    func test_SwiftTargetImplicitXcprivacy_bundlesPrivacyManifest() throws {
        // ImplicitXcprivacy ships PrivacyInfo.xcprivacy with no `resources` entry in
        // Package.swift (tools-version 6.0). rspm must generate a resource bundle for
        // it via the xcprivacyCopied auto-discovery rule.
        XCTAssertEqual(ImplicitXcprivacy.answer(), 42)
        let bundle = try XCTUnwrap(
            Bundle.bundle(named: "swift-target-implicit-xcprivacy_ImplicitXcprivacy")
        )
        XCTAssertNotNil(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    }

    func test_CLibWithResources_bundlesPrivacyManifest() throws {
        XCTAssertEqual(c_lib_with_resources_answer(), 42)
        let bundle = try XCTUnwrap(
            Bundle.bundle(named: "c-package-with-resources_CLibWithResources")
        )
        XCTAssertNotNil(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    }

    func test_AppLovinSDKResources() throws {
        let url = ALResourceManager.resourceBundleURL
        XCTAssertNotNil(url)
    }

    // ObjcLibB depends on ObjcLibA; each must import its own accessor header.
    func test_objcResourceBundleAccessor_privatePerTarget() {
        let bundleA = ObjcLibABundle()
        let bundleB = ObjcLibBBundle()
        XCTAssertNotNil(bundleA)
        XCTAssertNotNil(bundleB)
        XCTAssertNotEqual(bundleA, bundleB)
    }

    func test_IterableDataModel() throws {
        // Log Iterable messages to an array
        class LogDelegate: IterableLogDelegate {
            var messages: [String] = []

            func log(level _: LogLevel, message: String) {
                messages.append(message)
            }
        }

        let logDelegate = LogDelegate()
        IterableLogUtil.sharedInstance = IterableLogUtil(
            dateProvider: SystemDateProvider(),
            logDelegate: logDelegate
        )

        // Create the persistence container from the bundled CoreData model
        let container: PersistentContainer? = PersistentContainer.initialize()
        XCTAssertNotNil(container)

        // Assert that the persistence container was successfully created
        let lastMessage = try XCTUnwrap(logDelegate.messages.last)
        XCTAssert(
            lastMessage.contains("Successfully loaded persistent store at:"),
            "Expected success log message. Found: \(logDelegate.messages.last ?? "nil")"
        )

        IterableLogUtil.sharedInstance = nil
    }
}

private class BundleFinder {}

extension Foundation.Bundle {
    static func bundle(named bundleName: String) -> Bundle? {
        let candidates = [
            // Bundle should be present here when the package is linked into an App.
            Bundle.main.resourceURL,

            // Bundle should be present here when the package is linked into a framework.
            Bundle(for: BundleFinder.self).resourceURL,

            // For command-line tools.
            Bundle.main.bundleURL,

            // Bundle should be present here when running previews from a different package (this is the path to "…/Debug-iphonesimulator/").
            Bundle(for: BundleFinder.self).resourceURL?.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent(),
            Bundle(for: BundleFinder.self).resourceURL?.deletingLastPathComponent().deletingLastPathComponent(),
        ]

        for candidate in candidates {
            let bundlePath = candidate?.appendingPathComponent(bundleName + ".bundle")
            if let bundle = bundlePath.flatMap(Bundle.init(url:)) {
                return bundle
            }
        }

        return nil
    }
}
