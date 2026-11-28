import Foundation

/// 1 枚の写真の自動補正レシピを求める（中立現像のヒストグラム測定 → 推定）。
///
/// RAW の現像を伴う重い処理なので、取り込み時にはまとめて実行せず、
/// `Catalog.autoTonePriority(focusedOn:)` の順に裏で 1 枚ずつ計算する想定。
public struct AutoToneService: Sendable {
    public let measurer: any ToneMeasuring
    public let estimator: AutoToneEstimator

    public init(measurer: any ToneMeasuring, estimator: AutoToneEstimator = .init()) {
        self.measurer = measurer
        self.estimator = estimator
    }

    public func recipe(for asset: PhotoAsset) async throws -> DevelopRecipe {
        estimator.estimate(from: try await measurer.luminanceHistogram(for: asset))
    }
}
