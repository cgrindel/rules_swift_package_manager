import MyLibrary
import XCTest

final class MyLibraryTests: XCTestCase {
    func testWrappedAnswer() {
        XCTAssertEqual(wrappedAnswer(), 42)
    }

    func testDirectAnswer() {
        XCTAssertEqual(directAnswer(), 42)
    }
}
