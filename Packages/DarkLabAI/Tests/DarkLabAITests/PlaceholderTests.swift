import XCTest
@testable import DarkLabAI

final class DarkLabAIPlaceholderTests: XCTestCase {
    func testReady() {
        XCTAssertTrue(DarkLabAIPlaceholder.ready)
    }
}
