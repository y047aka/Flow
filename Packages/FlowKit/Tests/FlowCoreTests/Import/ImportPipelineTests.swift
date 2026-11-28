import XCTest
@testable import FlowCore

final class ImportPipelineTests: XCTestCase {
    func testEndToEnd() async throws {
        let files = ["0_0.0", "2_0.1", "4_2.0", "172800_2.0", "broken_0"].map { URL(fileURLWithPath: "/card/\($0).raw") }
        let pipeline = ImportPipeline(
            metadataReader: FakeMetadataReader(),
            analyzer: FakeAnalyzer(),
            maximumConcurrency: 2
        )
        let stages = LockedArray<ImportPipeline.Stage>()
        let result = try await pipeline.run(files: files, progress: { stages.append($0.stage) })

        XCTAssertEqual(result.failures.count, 1)
        XCTAssertEqual(result.catalog.assets.count, 4)
        XCTAssertEqual(result.catalog.scenes.count, 2)
        XCTAssertEqual(result.catalog.scenes[0].groups.count, 2)
        // シャープネスが高い 2 枚目がベスト
        let firstGroup = result.catalog.scenes[0].groups[0]
        XCTAssertEqual(result.catalog.assets[firstGroup.bestAssetID!]?.fileName, "2_0.1.raw")
        XCTAssertEqual(Set(stages.values), [.readingMetadata, .analyzing, .grouping])
        // 自動補正は取り込みでは計算しない（撮って出しのまま）
        XCTAssertTrue(result.catalog.autoRecipes.isEmpty)
        XCTAssertEqual(result.catalog.recipe(for: firstGroup.bestAssetID!), DevelopRecipe())
    }
}
