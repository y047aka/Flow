import XCTest
@testable import FlowCore

final class RegroupingTests: XCTestCase {
    func testStricterThresholdSplitsGroupsAndKeepsIDsStable() {
        let a = makeAsset("a", at: 0), b = makeAsset("b", at: 2), c = makeAsset("c", at: 4)
        let analyses: [PhotoAsset.ID: ImageAnalysis] = [
            a.id: ImageAnalysis(featureVector: vector(angle: 0)),
            b.id: ImageAnalysis(featureVector: vector(angle: 0.1)),   // 距離 ≈ 0.10
            c.id: ImageAnalysis(featureVector: vector(angle: 0.45)),  // b との距離 ≈ 0.35
        ]
        let loose = Catalog(assets: [a.id: a, b.id: b, c.id: c], analyses: analyses).regrouped(with: .default)
        let strict = loose.regrouped(with: loose.grouping.with(similarityThreshold: 0.2))

        XCTAssertEqual(loose.scenes.flatMap(\.groups).map(\.assetIDs.count), [3])
        XCTAssertEqual(strict.scenes.flatMap(\.groups).map(\.assetIDs.count), [2, 1])
        XCTAssertEqual(strict.grouping.similarityThreshold, 0.2)
        // 先頭の写真が同じシーン・グループは ID が変わらない
        XCTAssertEqual(loose.scenes.map(\.id), strict.scenes.map(\.id))
        XCTAssertEqual(loose.scenes[0].groups[0].id, strict.scenes[0].groups[0].id)
    }
}

// 連写判定（1 秒以内）に当たらないよう、見た目の判定のテストは 2 秒間隔で並べる。

final class LinksBySceneTests: XCTestCase {
    func testLinksBySceneListsConsecutivePairsPerScene() {
        let assets = [makeAsset("a", at: 0), makeAsset("b", at: 2), makeAsset("c", at: 4), makeAsset("d", at: 86_400)]
        let catalog = Catalog(assets: Dictionary(uniqueKeysWithValues: assets.map { ($0.id, $0) })).regrouped(with: .default)
        let links = catalog.linksByScene
        XCTAssertEqual(catalog.scenes.count, 2)
        XCTAssertEqual(links[catalog.scenes[0].id]?.map(\.next.fileName), ["b", "c"])
        XCTAssertEqual(links[catalog.scenes[1].id]?.isEmpty, true)
        XCTAssertEqual(links[catalog.scenes[0].id]?.map(\.id), [assets[1].id, assets[2].id])
    }
}
