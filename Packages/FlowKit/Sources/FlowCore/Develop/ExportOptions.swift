import Foundation

public struct ExportOptions: Codable, Hashable, Sendable {
    public enum Format: String, Codable, CaseIterable, Sendable {
        case heic, jpeg, tiff16

        public var fileExtension: String {
            switch self {
            case .heic: "heic"
            case .jpeg: "jpg"
            case .tiff16: "tiff"
            }
        }
    }

    public enum ColorSpace: String, Codable, CaseIterable, Sendable {
        case sRGB, displayP3
    }

    public let format: Format
    public let colorSpace: ColorSpace
    /// 非可逆圧縮の品質 0...1。
    public let quality: Double
    /// 長辺の最大ピクセル数。nil なら原寸。
    public let maximumPixelSize: Int?

    public init(format: Format = .heic, colorSpace: ColorSpace = .displayP3, quality: Double = 0.9, maximumPixelSize: Int? = nil) {
        self.format = format
        self.colorSpace = colorSpace
        self.quality = quality
        self.maximumPixelSize = maximumPixelSize
    }
}
