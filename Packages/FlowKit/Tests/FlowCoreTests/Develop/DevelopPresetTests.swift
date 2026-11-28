import XCTest
@testable import FlowCore

final class DevelopPresetTests: XCTestCase {
    func testAsShotIgnoresAutoTone() {
        let result = DevelopPreset.asShot.apply(to: DevelopRecipe(exposure: 0.8, highlights: 0.4))
        XCTAssertEqual(result.exposure, 0)
        XCTAssertEqual(result.highlights, 0)
    }

    func testPresetAddsAndClamps() {
        let result = DevelopPreset.crisp.apply(to: DevelopRecipe(vibrance: 0.95))
        XCTAssertEqual(result.vibrance, 1)
        XCTAssertEqual(result.contrast, 0.15, accuracy: 1e-9)
    }

    func testMonochrome() {
        XCTAssertTrue(DevelopPreset.monochrome.apply(to: DevelopRecipe()).monochrome)
    }
}
