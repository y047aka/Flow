import XCTest
@testable import FlowCore

final class SceneSegmenterTests: XCTestCase {
    // baseDate は 2023-11-14 22:13:20 UTC。日付判定は UTC・朝 4 時切り替えで行う。
    let segmenter = SceneSegmenter(configuration: .init(timeZone: TimeZone(identifier: "UTC")!))

    func testSplitsOnlyByShootingDay() {
        // 撮影間隔が空いても同じ撮影日なら 1 シーン。朝 4 時を越えたら別シーン。
        let assets = [
            makeAsset("c.raw", at: 2000),
            makeAsset("a.raw", at: 0),
            makeAsset("b.raw", at: 30),
            makeAsset("d.raw", at: 21000),
        ]
        XCTAssertEqual(segmenter.segment(assets).map { $0.map(\.fileName) }, [["a.raw", "b.raw", "c.raw"], ["d.raw"]])
    }

    func testDistantLocationsOnSameDayStayTogether() {
        let tokyo = GeoCoordinate(latitude: 35.681, longitude: 139.767)
        let yokohama = GeoCoordinate(latitude: 35.466, longitude: 139.622)
        let assets = [makeAsset("a.raw", at: 0, location: tokyo), makeAsset("b.raw", at: 60, location: yokohama)]
        XCTAssertEqual(segmenter.segment(assets).count, 1)
    }

    func testMidnightDoesNotSplitBeforeDayStartHour() {
        // 23:50 と翌 0:03 は同じ撮影日（朝 4 時まで前日扱い）
        let assets = [makeAsset("a.raw", at: 5800), makeAsset("b.raw", at: 6600)]
        XCTAssertEqual(segmenter.segment(assets).count, 1)
    }

    func testDayStartHourSplits() {
        // 3:46 と 4:03 は別の撮影日
        let assets = [makeAsset("a.raw", at: 20000), makeAsset("b.raw", at: 21000)]
        XCTAssertEqual(segmenter.segment(assets).count, 2)
    }

    func testUndatedAssetsGoLast() {
        let assets = [makeAsset("x.raw", at: nil), makeAsset("a.raw", at: 0)]
        XCTAssertEqual(segmenter.segment(assets).map { $0.map(\.fileName) }, [["a.raw"], ["x.raw"]])
    }

    func testSameSecondIsOrderedByFileName() {
        let assets = [makeAsset("b.raw", at: 0), makeAsset("a.raw", at: 0)]
        XCTAssertEqual(segmenter.segment(assets).first?.map(\.fileName), ["a.raw", "b.raw"])
    }
}
