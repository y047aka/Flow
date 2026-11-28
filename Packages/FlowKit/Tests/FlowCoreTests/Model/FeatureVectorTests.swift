import XCTest
@testable import FlowCore

final class FeatureVectorCodingTests: XCTestCase {
    func testRoundTripAsBytes() throws {
        let vector = FeatureVector([0, 1.5, -2.25, .pi, Float.leastNonzeroMagnitude])
        let data = try JSONEncoder().encode(vector)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"data\""))
        XCTAssertEqual(try JSONDecoder().decode(FeatureVector.self, from: data), vector)
    }

    func testDecodesOlderArrayFormat() throws {
        let decoded = try JSONDecoder().decode(FeatureVector.self, from: Data(#"{"values":[0.5,-1]}"#.utf8))
        XCTAssertEqual(decoded, FeatureVector([0.5, -1]))
    }

    func testBytesAreSmallerThanArray() throws {
        // 実際の特徴ベクトルに近い、桁の多い値（正規化済み 768 次元）
        let raw = (0..<768).map { sin(Float($0) * 1.618) }
        let norm = raw.map { $0 * $0 }.sum().squareRoot()
        let vector = FeatureVector(raw.map { $0 / norm })
        let encoder = CatalogStore.encoder
        let bytes = try encoder.encode(vector).count
        let array = try encoder.encode(["values": vector.values]).count
        XCTAssertLessThan(bytes, array / 2)
    }
}
