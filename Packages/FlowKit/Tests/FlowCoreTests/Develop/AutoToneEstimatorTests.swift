import XCTest
@testable import FlowCore

final class AutoToneEstimatorTests: XCTestCase {
    func testWellExposedImageIsLeftAlone() {
        let samples = (0..<1000).map { Float($0 % 100) / 100 * 0.84 }  // 中央値 ≈ 0.42
        let recipe = AutoToneEstimator().estimate(from: LuminanceHistogram(samples: samples))
        XCTAssertEqual(recipe.exposure, 0)
        XCTAssertEqual(recipe.highlights, 0)
        XCTAssertEqual(recipe, DevelopRecipe())
    }

    func testUnderexposedImageIsBrightenedConservatively() {
        let samples = (0..<1000).map { Float($0 % 100) / 100 * 0.3 + 0.05 }  // 中央値 ≈ 0.2
        let recipe = AutoToneEstimator().estimate(from: LuminanceHistogram(samples: samples))
        XCTAssertGreaterThan(recipe.exposure, 0.5)
        XCTAssertLessThanOrEqual(recipe.exposure, 1.0)
    }

    func testClippedHighlightsAreRecovered() {
        var samples = [Float](repeating: 0.45, count: 900)
        samples += [Float](repeating: 1.0, count: 100)  // 10% 白飛び
        let recipe = AutoToneEstimator().estimate(from: LuminanceHistogram(samples: samples))
        XCTAssertGreaterThan(recipe.highlights, 0.5)
    }

    func testEmptyHistogramGivesNeutralRecipe() {
        XCTAssertEqual(AutoToneEstimator().estimate(from: LuminanceHistogram(bins: [])), DevelopRecipe())
    }
}
