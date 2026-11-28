import Foundation

/// 特徴ベクトル。距離はユークリッド距離（Vision の computeDistance と同じ定義）。
///
/// カタログには Float32 のバイト列（Base64）として保存する。数値の配列で保存するより 2〜3 倍小さい。
/// 以前のバージョンが保存した数値の配列も読み込める。
public struct FeatureVector: Codable, Hashable, Sendable {
    public let values: [Float]

    public init(_ values: [Float]) {
        self.values = values
    }

    public func distance(to other: FeatureVector) -> Float {
        precondition(values.count == other.values.count, "FeatureVector の次元が一致しません")
        return zip(values, other.values)
            .reduce(Float.zero) { sum, pair in sum + (pair.0 - pair.1) * (pair.0 - pair.1) }
            .squareRoot()
    }

    private enum CodingKeys: String, CodingKey {
        case values  // 以前の形式: [Float]
        case data    // 現在の形式: Float32（リトルエンディアン）のバイト列
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let data = try container.decodeIfPresent(Data.self, forKey: .data) {
            self.values = stride(from: 0, to: data.count - data.count % 4, by: 4).map { offset in
                Float(bitPattern: data[data.startIndex + offset ..< data.startIndex + offset + 4]
                    .enumerated()
                    .reduce(UInt32(0)) { bits, byte in bits | UInt32(byte.element) << (8 * UInt32(byte.offset)) })
            }
        } else {
            self.values = try container.decode([Float].self, forKey: .values)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let bytes = values.flatMap { value in
            (0..<4).map { UInt8(truncatingIfNeeded: value.bitPattern >> (8 * UInt32($0))) }
        }
        try container.encode(Data(bytes), forKey: .data)
    }
}
