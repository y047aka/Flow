import Foundation

/// 輝度ヒストグラム（ガンマ補正後の 0...1 を等分したビン）。
public struct LuminanceHistogram: Codable, Hashable, Sendable {
    public let bins: [Int]

    public init(bins: [Int]) {
        self.bins = bins
    }

    /// 0...1 の輝度値の列から作る。
    public init(samples: some Sequence<Float>, binCount: Int = 256) {
        self.bins = samples.reduce(into: [Int](repeating: 0, count: binCount)) { bins, value in
            bins[Int((value.clamped(to: 0...1) * Float(binCount - 1)).rounded())] += 1
        }
    }

    public var total: Int { bins.sum() }

    /// 各ビンの代表輝度（0...1）と画素数の組。
    private var levels: [(level: Double, count: Int)] {
        let maxIndex = Double(max(bins.count - 1, 1))
        return bins.enumerated().map { (level: Double($0.offset) / maxIndex, count: $0.element) }
    }

    private var isMeasurable: Bool { total > 0 && bins.count > 1 }

    /// 累積分布が p (0...1) に達する輝度値。
    public func percentile(_ p: Double) -> Double {
        guard isMeasurable else { return 0 }
        let target = Double(total) * p
        return zip(levels, bins.cumulativeSums())
            .first { Double($0.1) >= target }?
            .0.level ?? 1
    }

    /// 輝度が範囲内にある画素の割合。
    public func fraction(in range: ClosedRange<Double>) -> Double {
        guard isMeasurable else { return 0 }
        let count = levels.filter { range.contains($0.level) }.map(\.count).sum()
        return Double(count) / Double(total)
    }
}
