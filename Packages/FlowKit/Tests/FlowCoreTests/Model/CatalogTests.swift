import XCTest
@testable import FlowCore

final class CatalogDerivationTests: XCTestCase {
    func testWithReturnsNewCatalogAndKeepsOriginal() {
        let original = Catalog(presetID: DevelopPreset.neutral.id)
        let changed = original.with(presetID: DevelopPreset.crisp.id).with(sourceFolderBookmark: Data([1]))
        XCTAssertEqual(original.preset, .neutral)
        XCTAssertNil(original.sourceFolderBookmark)
        XCTAssertEqual(changed.preset, .crisp)
        XCTAssertEqual(changed.sourceFolderBookmark, Data([1]))
        XCTAssertNil(changed.with(sourceFolderBookmark: nil).sourceFolderBookmark)
    }
}

final class CatalogTests: XCTestCase {
    func testRoundTripThroughStore() throws {
        let asset = makeAsset("a.cr3", at: 0)
        let recipe = DevelopRecipe(whiteBalance: .custom(temperature: 5200, tint: 4))
        let catalog = Catalog(
            assets: [asset.id: asset],
            analyses: [asset.id: ImageAnalysis(featureVector: vector(angle: 0), aestheticsScore: 0.3)],
            autoRecipes: [asset.id: recipe],
            presetID: DevelopPreset.soft.id
        ).regrouped(with: .default)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("catalog.json")
        let store = CatalogStore(fileURL: url)
        try store.save(catalog)
        let loaded = try XCTUnwrap(try store.load())

        XCTAssertEqual(loaded.assets, catalog.assets)
        XCTAssertEqual(loaded.analyses, catalog.analyses)
        XCTAssertEqual(loaded.autoRecipes, catalog.autoRecipes)
        XCTAssertEqual(loaded.scenes, catalog.scenes)
        XCTAssertEqual(loaded.preset, .soft)
        XCTAssertEqual(loaded.grouping, .default)
        XCTAssertEqual(loaded.bestAssets.map(\.id), [asset.id])
    }
}
