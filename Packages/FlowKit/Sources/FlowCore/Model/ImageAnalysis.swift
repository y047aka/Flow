import Foundation

/// 画像解析の結果。プラットフォーム固有の型を含まないため、どの OS の解析器でも生成できる。
public struct ImageAnalysis: Codable, Hashable, Sendable {
    /// 類似度比較用の、画像全体の特徴ベクトル（Vision の FeaturePrint など）。
    public let featureVector: FeatureVector?
    /// 画像を 2×2 に分けた領域ごとの特徴ベクトル（左上・右上・左下・右下の順）。
    /// 構図内の人や物の位置の違いを捉えるために使う。古いカタログには無い。
    public let tileFeatureVectors: [FeatureVector]?
    /// 写真としての美しさ（-1...1 程度。Vision の overallScore）。
    public let aestheticsScore: Float?
    /// スクリーンショットや書類など「記録用」の写真か。
    public let isUtility: Bool?
    /// シャープネス（ラプラシアン分散を 0...1 に正規化）。ブレ・ピンボケ判定用。
    public let sharpness: Float?
    /// 検出された顔の数。
    public let faceCount: Int
    /// 顔の写りの品質（目つむり・ブレ・向き）の最小値 0...1。顔が無ければ nil。
    public let minimumFaceQuality: Float?

    public init(
        featureVector: FeatureVector? = nil,
        tileFeatureVectors: [FeatureVector]? = nil,
        aestheticsScore: Float? = nil,
        isUtility: Bool? = nil,
        sharpness: Float? = nil,
        faceCount: Int = 0,
        minimumFaceQuality: Float? = nil
    ) {
        self.featureVector = featureVector
        self.tileFeatureVectors = tileFeatureVectors
        self.aestheticsScore = aestheticsScore
        self.isUtility = isUtility
        self.sharpness = sharpness
        self.faceCount = faceCount
        self.minimumFaceQuality = minimumFaceQuality
    }
}
