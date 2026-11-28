import Foundation

/// 同じカメラで続けて撮った 2 枚の、グループ分けの判定。
public struct PhotoLink: Hashable, Sendable {
    public let previous: PhotoAsset
    public let next: PhotoAsset
    public let decision: LinkDecision
}

extension PhotoLink: Identifiable {
    /// 後の写真は 1 つの判定にしか現れないので、その ID で識別できる。
    public var id: PhotoAsset.ID { next.id }
}

/// 写真を直前のグループに入れたか、その理由。
public enum LinkDecision: Hashable, Sendable {
    /// 連写のため同じグループ（見た目は比べない）。
    case burst(interval: TimeInterval)
    /// 見た目が近いため同じグループ。距離はグループの直近メンバーのうち最も近いもの。
    case similar(distance: VisualDistance)
    /// 見た目が離れているため別グループ。特徴ベクトルが無く比べられなかった場合は nil。
    case different(distance: VisualDistance?)

    public var joins: Bool {
        switch self {
        case .burst, .similar: true
        case .different: false
        }
    }
}

/// 2 枚の見た目の距離と、その内訳。
public struct VisualDistance: Hashable, Sendable {
    /// 判定に使う距離（画像全体と領域ごとの平均を混ぜたもの）。
    public let combined: Float
    /// 画像全体の特徴ベクトルの距離。
    public let whole: Float
    /// 2×2 の領域ごとの距離の平均。領域ごとの比較をしていなければ nil。
    public let tiles: Float?

    public init(combined: Float, whole: Float, tiles: Float?) {
        self.combined = combined
        self.whole = whole
        self.tiles = tiles
    }
}
