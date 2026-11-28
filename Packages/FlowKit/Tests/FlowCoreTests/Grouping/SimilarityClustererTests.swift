import XCTest
@testable import FlowCore

final class SimilarityClustererTests: XCTestCase {
    func testGroupsSimilarConsecutiveShots() {
        let a = makeAsset("a", at: 0), b = makeAsset("b", at: 2), c = makeAsset("c", at: 4), d = makeAsset("d", at: 6)
        let analyses: [PhotoAsset.ID: ImageAnalysis] = [
            a.id: ImageAnalysis(featureVector: vector(angle: 0)),
            b.id: ImageAnalysis(featureVector: vector(angle: 0.1)),
            c.id: ImageAnalysis(featureVector: vector(angle: 2.0)),  // 全く違う構図
            d.id: ImageAnalysis(featureVector: vector(angle: 2.05)),
        ]
        let groups = SimilarityClusterer().cluster([a, b, c, d], analyses: analyses)
        XCTAssertEqual(groups.map { $0.map(\.fileName) }, [["a", "b"], ["c", "d"]])
    }

    func testSimilarShotsJoinRegardlessOfTimeGap() {
        // 撮影間隔は問わない: 10 分空いても見た目が近ければ同じグループ
        let a = makeAsset("a", at: 0), b = makeAsset("b", at: 600)
        let analyses = [a.id: ImageAnalysis(featureVector: vector(angle: 0)), b.id: ImageAnalysis(featureVector: vector(angle: 0))]
        XCTAssertEqual(SimilarityClusterer().cluster([a, b], analyses: analyses).count, 1)
    }

    func testLinksRecordDecisions() {
        let a = makeAsset("a", at: 0), b = makeAsset("b", at: 0.5), c = makeAsset("c", at: 10), d = makeAsset("d", at: 20), e = makeAsset("e", at: 30)
        let analyses: [PhotoAsset.ID: ImageAnalysis] = [
            a.id: ImageAnalysis(featureVector: vector(angle: 0)),
            b.id: ImageAnalysis(featureVector: vector(angle: 2.0)),
            c.id: ImageAnalysis(featureVector: vector(angle: 2.1)),   // b との距離 ≈ 0.10
            d.id: ImageAnalysis(featureVector: vector(angle: 0.5)),   // 遠い
        ]
        let result = SimilarityClusterer().clusterWithLinks([a, b, c, d, e], analyses: analyses)
        XCTAssertEqual(result.links.map(\.next.fileName), ["b", "c", "d", "e"])
        XCTAssertEqual(result.links[0].decision, .burst(interval: 0.5))
        guard case .similar(let near) = result.links[1].decision else { return XCTFail("\(result.links[1].decision)") }
        XCTAssertEqual(near.combined, 0.1, accuracy: 0.01)
        XCTAssertNil(near.tiles) // 領域ごとの特徴ベクトルが無ければ画像全体のみ
        guard case .different(let far?) = result.links[2].decision else { return XCTFail("\(result.links[2].decision)") }
        XCTAssertGreaterThan(far.combined, 0.38)
        XCTAssertEqual(result.links[3].decision, .different(distance: nil)) // 特徴ベクトルなし
        XCTAssertEqual(result.groups.map { $0.map(\.fileName) }, [["a", "b", "c"], ["d"], ["e"]])
    }

    func testMissingAnalysisMakesSingleton() {
        let a = makeAsset("a", at: 0), b = makeAsset("b", at: 2)
        let analyses = [a.id: ImageAnalysis(featureVector: vector(angle: 0))]
        XCTAssertEqual(SimilarityClusterer().cluster([a, b], analyses: analyses).count, 2)
    }

    func testComparisonWindowToleratesDrift() {
        // a→b→c と少しずつ構図が変わる（パン撮影など）。隣同士が近ければ同じグループ。
        let assets = (0..<4).map { makeAsset("p\($0)", at: TimeInterval($0 * 2)) }
        var analyses: [PhotoAsset.ID: ImageAnalysis] = [:]
        for (i, asset) in assets.enumerated() { analyses[asset.id] = ImageAnalysis(featureVector: vector(angle: Float(i) * 0.3)) }
        XCTAssertEqual(SimilarityClusterer().cluster(assets, analyses: analyses).count, 1)
    }

    // MARK: 連写

    func testBurstStaysTogetherEvenIfLooksDifferent() {
        // 動く被写体の連写: 0.2 秒間隔で見た目は大きく変わる
        let assets = (0..<5).map { makeAsset("b\($0)", at: Double($0) * 0.2, camera: "X1") }
        let analyses = Dictionary(uniqueKeysWithValues: assets.enumerated().map {
            ($1.id, ImageAnalysis(featureVector: vector(angle: Float($0) * 1.0)))
        })
        XCTAssertEqual(SimilarityClusterer().cluster(assets, analyses: analyses).count, 1)
    }

    func testBurstWithoutSubsecondsIsDetected() {
        // サブ秒を記録しないカメラ: 同じ秒は間隔 0、隣の秒は間隔 1
        let assets = [0, 0, 0, 1, 1].enumerated().map { makeAsset("b\($0)", at: TimeInterval($1)) }
        XCTAssertEqual(SimilarityClusterer().cluster(assets, analyses: [:]).count, 1)
    }

    func testGapLongerThanBurstUsesVisualSimilarity() {
        let a = makeAsset("a", at: 0), b = makeAsset("b", at: 1.5)
        let analyses = [a.id: ImageAnalysis(featureVector: vector(angle: 0)), b.id: ImageAnalysis(featureVector: vector(angle: 2.0))]
        XCTAssertEqual(SimilarityClusterer().cluster([a, b], analyses: analyses).count, 2)
    }

    // MARK: カメラの区別

    func testDifferentModelsNeverShareGroup() {
        // 2 台で交互に同じ瞬間を撮影。見た目も同じだが、カメラごとに別のグループになる。
        let assets = [
            makeAsset("a1", at: 0.0, camera: "X1"), makeAsset("b1", at: 0.1, camera: "Z9"),
            makeAsset("a2", at: 0.5, camera: "X1"), makeAsset("b2", at: 0.6, camera: "Z9"),
        ]
        let analyses = Dictionary(uniqueKeysWithValues: assets.map { ($0.id, ImageAnalysis(featureVector: vector(angle: 0))) })
        let groups = SimilarityClusterer().cluster(assets, analyses: analyses)
        // 各カメラの写真は交互に挟まれていても 1 つにまとまり、グループは先頭の写真の撮影順に並ぶ
        XCTAssertEqual(groups.map { $0.map(\.fileName) }, [["a1", "a2"], ["b1", "b2"]])
    }

    func testSerialNumberDistinguishesBodiesOfSameModel() {
        let assets = [
            makeAsset("a1", at: 0.0, camera: "X1", serial: "111"),
            makeAsset("b1", at: 0.1, camera: "X1", serial: "222"),
            makeAsset("a2", at: 0.2, camera: "X1", serial: "111"),
        ]
        let groups = SimilarityClusterer().cluster(assets, analyses: [:])
        XCTAssertEqual(groups.map { $0.map(\.fileName) }, [["a1", "a2"], ["b1"]])
    }

    func testSameModelWithoutSerialIsTreatedAsOneCamera() {
        // シリアル番号が無ければ機種で識別するので、同じ機種 2 台の同時撮影は区別できない（許容）
        let assets = [makeAsset("a1", at: 0.0, camera: "X1"), makeAsset("b1", at: 0.1, camera: "X1")]
        XCTAssertEqual(SimilarityClusterer().cluster(assets, analyses: [:]).count, 1)
    }
}

final class TileComparisonTests: XCTestCase {
    /// 全体は同じ、領域ごとの距離が tileAngle だけ違う 2 枚（2 秒間隔なので連写には当たらない）。
    private func pair(tileAngle: Float) -> ([PhotoAsset], [PhotoAsset.ID: ImageAnalysis]) {
        let a = makeAsset("a", at: 0), b = makeAsset("b", at: 2)
        let tilesA = (0..<4).map { _ in vector(angle: 0) }
        // 右下の領域だけ違う（例: 同じ構図で、右下に写る人が違う）
        let tilesB = [vector(angle: 0), vector(angle: 0), vector(angle: 0), vector(angle: tileAngle)]
        return ([a, b], [
            a.id: ImageAnalysis(featureVector: vector(angle: 0), tileFeatureVectors: tilesA),
            b.id: ImageAnalysis(featureVector: vector(angle: 0.2), tileFeatureVectors: tilesB),
        ])
    }

    func testTileDifferenceSplitsSameComposition() {
        let (assets, analyses) = pair(tileAngle: 2.0)
        // 全体の距離 ≈ 0.20 だけなら同じグループ
        XCTAssertEqual(SimilarityClusterer(configuration: .init(tileWeight: 0)).cluster(assets, analyses: analyses).count, 1)
        // 領域ごとの平均 ≈ 0.84/4 = 0.21 → 混ぜた距離 ≈ 0.21 → まだ同じ
        // 領域の差を大きくすると別グループになる
        let (assets2, analyses2) = pair(tileAngle: 3.1)
        let clusterer = SimilarityClusterer(configuration: .init(maximumDistance: 0.3))
        XCTAssertEqual(clusterer.cluster(assets2, analyses: analyses2).count, 2)
        XCTAssertEqual(SimilarityClusterer(configuration: .init(maximumDistance: 0.3, tileWeight: 0)).cluster(assets2, analyses: analyses2).count, 1)
    }

    func testCombinedDistanceBreakdown() {
        let (_, analyses) = pair(tileAngle: 2.0)
        let values = Array(analyses.values).sorted { ($0.featureVector?.values[1] ?? 0) < ($1.featureVector?.values[1] ?? 0) }
        let distance = try! XCTUnwrap(SimilarityClusterer().visualDistance(values[0], values[1]))
        let tile = 2 * sin(Float(1.0))  // 角度 2.0 の距離
        XCTAssertEqual(distance.whole, 2 * sin(0.1), accuracy: 1e-4)
        XCTAssertEqual(distance.tiles!, tile / 4, accuracy: 1e-4)
        XCTAssertEqual(distance.combined, 0.5 * distance.whole + 0.5 * distance.tiles!, accuracy: 1e-5)
    }

    func testMissingTilesFallBackToWholeImage() {
        let a = ImageAnalysis(featureVector: vector(angle: 0), tileFeatureVectors: (0..<4).map { _ in vector(angle: 0) })
        let b = ImageAnalysis(featureVector: vector(angle: 0.3))  // 古いカタログの写真
        let distance = try! XCTUnwrap(SimilarityClusterer().visualDistance(a, b))
        XCTAssertNil(distance.tiles)
        XCTAssertEqual(distance.combined, distance.whole)
    }

    func testSettingsToggleControlsTileWeight() {
        XCTAssertEqual(GroupingSettings.default.grouper.clusterer.configuration.tileWeight, 0.5)
        XCTAssertEqual(GroupingSettings.default.with(usesTileComparison: false).grouper.clusterer.configuration.tileWeight, 0)
    }

    func testSettingsDecodeFromOlderVersion() throws {
        let decoded = try JSONDecoder().decode(GroupingSettings.self, from: Data(#"{"similarityThreshold":0.3,"sceneDistance":500}"#.utf8))
        XCTAssertEqual(decoded, GroupingSettings(similarityThreshold: 0.3, usesTileComparison: true))
    }
}
