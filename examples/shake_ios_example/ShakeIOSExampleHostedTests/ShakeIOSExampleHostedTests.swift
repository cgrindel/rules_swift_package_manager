import XCTest

/// Runs inside the app (see `test_host`), so it checks the app that Bazel built
/// and bundled. The test target does not depend on the Shake package. Anything
/// it finds from Shake got there through the app.
final class ShakeIOSExampleHostedTests: XCTestCase {
  func test_runsInsideTheApp() {
    XCTAssertEqual(Bundle.main.bundleIdentifier, "com.exampel.ShakeIOSExample")
  }

  func test_shakeFrameworkIsLoadedFromTheAppBundle() throws {
    let shakeClass: AnyClass = try XCTUnwrap(
      NSClassFromString("SHKShake"),
      "The Shake framework is not loaded in the app."
    )
    let frameworkPath = Bundle(for: shakeClass).bundleURL.resolvingSymlinksInPath().path
    let appFrameworksPath = try XCTUnwrap(Bundle.main.privateFrameworksURL)
      .resolvingSymlinksInPath().path
    XCTAssertEqual(frameworkPath, appFrameworksPath + "/Shake.framework")
  }

  func test_shakeResourcesAreInTheAppBundle() throws {
    let shakeClass: AnyClass = try XCTUnwrap(NSClassFromString("SHKShake"))
    let framework = Bundle(for: shakeClass)
    XCTAssertNotNil(framework.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    XCTAssertNotNil(framework.url(forResource: "Roobert-Bold", withExtension: "otf"))
  }
}
