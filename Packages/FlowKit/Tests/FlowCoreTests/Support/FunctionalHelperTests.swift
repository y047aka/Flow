import XCTest
@testable import FlowCore

final class FunctionalHelperTests: XCTestCase {
    func testChunked() {
        XCTAssertEqual([1, 2, 4, 5, 7].chunked { $1 - $0 == 1 }, [[1, 2], [4, 5], [7]])
        XCTAssertEqual([Int]().chunked { _, _ in true }, [])
    }

    func testCumulativeSums() {
        XCTAssertEqual([1, 2, 3].cumulativeSums(), [1, 3, 6])
    }
}
