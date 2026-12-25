import XCTest
@testable import DarkLabPhotos

final class DarkLabPhotosPlaceholderTests: XCTestCase {
    func testReady() {
        XCTAssertTrue(DarkLabPhotosPlaceholder.ready)
    }
}
